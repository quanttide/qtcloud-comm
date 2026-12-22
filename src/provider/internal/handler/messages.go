package handler

import (
	"encoding/json"
	"net/http"
	"strings"
	"time"

	"github.com/quanttide/quanttide-auth-toolkit/packages/go/pkg/identity"

	"github.com/quanttide/qtcloud-connect/provider/internal/domain"
	"github.com/quanttide/qtcloud-connect/provider/internal/storage"
)

const (
	maxMessageContentLength = 4000
	maxMessageRecipients    = 50
)

// MessageHandler 是消息 API 处理器：登录用户发消息，只能看到自己参与的消息。
type MessageHandler struct {
	storage *storage.Storage
	auth    *identity.Client
}

// NewMessageHandler 创建新的消息处理器。
func NewMessageHandler(s *storage.Storage, auth *identity.Client) *MessageHandler {
	return &MessageHandler{storage: s, auth: auth}
}

// CreateMessageRequest 是发消息请求。发送人由身份云凭据派生，客户端不能自报。
type CreateMessageRequest struct {
	Content    string   `json:"content"`
	Recipients []string `json:"recipients"`
}

// CreateMessage 发一条消息给指定用户。
func (h *MessageHandler) CreateMessage(w http.ResponseWriter, r *http.Request) {
	user, ok := requireUser(h.auth, w, r)
	if !ok {
		return
	}

	var req CreateMessageRequest
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		writeError(w, "invalid request body", http.StatusBadRequest)
		return
	}
	content := strings.TrimSpace(req.Content)
	if content == "" {
		writeError(w, "content is required", http.StatusBadRequest)
		return
	}
	if len(content) > maxMessageContentLength {
		writeError(w, "content is too long", http.StatusBadRequest)
		return
	}

	recipients := normalizeRecipients(req.Recipients)
	if len(recipients) == 0 {
		writeError(w, "recipients is required", http.StatusBadRequest)
		return
	}
	if len(recipients) > maxMessageRecipients {
		writeError(w, "too many recipients", http.StatusBadRequest)
		return
	}

	now := time.Now().UTC()
	msg := &domain.Message{
		ID:         newID(),
		Content:    content,
		Type:       "user",
		Sender:     messageUserLabel(user),
		Recipients: recipients,
		CreatedAt:  now,
	}
	if err := h.storage.AddMessage(msg); err != nil {
		writeError(w, err.Error(), http.StatusInternalServerError)
		return
	}

	writeJSON(w, msg, http.StatusCreated)
}

// ListMessages 列出当前用户参与的消息；没有收发人的历史消息对所有登录用户可见。
func (h *MessageHandler) ListMessages(w http.ResponseWriter, r *http.Request) {
	user, ok := requireUser(h.auth, w, r)
	if !ok {
		return
	}

	messages, err := h.storage.ListMessages()
	if err != nil {
		writeError(w, err.Error(), http.StatusInternalServerError)
		return
	}

	visible := make([]*domain.Message, 0, len(messages))
	for _, message := range messages {
		if messageVisibleTo(message, user) {
			visible = append(visible, message)
		}
	}
	writeJSON(w, visible, http.StatusOK)
}

// GetMessage 获取消息详情；不属于当前消息的返回 404，不暴露存在性。
func (h *MessageHandler) GetMessage(w http.ResponseWriter, r *http.Request) {
	user, ok := requireUser(h.auth, w, r)
	if !ok {
		return
	}

	id := r.PathValue("id")
	if id == "" {
		writeError(w, "missing id", http.StatusBadRequest)
		return
	}

	msg, err := h.storage.GetMessage(id)
	if err != nil {
		writeError(w, err.Error(), http.StatusInternalServerError)
		return
	}
	if msg == nil || !messageVisibleTo(msg, user) {
		writeError(w, "not found", http.StatusNotFound)
		return
	}

	writeJSON(w, msg, http.StatusOK)
}

// messageVisibleTo 判断消息是否属于当前用户。没有收发人的历史消息按公共消息处理。
func messageVisibleTo(message *domain.Message, user identity.User) bool {
	if message == nil {
		return false
	}
	if message.Sender == "" && len(message.Recipients) == 0 {
		return true
	}
	if messageMatchesUser(message.Sender, user) {
		return true
	}
	for _, recipient := range message.Recipients {
		if messageMatchesUser(recipient, user) {
			return true
		}
	}
	return false
}

func messageMatchesUser(value string, user identity.User) bool {
	if value == "" {
		return false
	}
	return strings.EqualFold(value, user.Username) ||
		strings.EqualFold(value, user.Sub)
}

func messageUserLabel(user identity.User) string {
	if user.Username != "" {
		return user.Username
	}
	return user.Sub
}

// normalizeRecipients 去掉空白项，并按不区分大小写去重。
func normalizeRecipients(values []string) []string {
	seen := make(map[string]struct{}, len(values))
	recipients := make([]string, 0, len(values))
	for _, value := range values {
		value = strings.TrimSpace(value)
		if value == "" {
			continue
		}
		key := strings.ToLower(value)
		if _, ok := seen[key]; ok {
			continue
		}
		seen[key] = struct{}{}
		recipients = append(recipients, value)
	}
	return recipients
}
