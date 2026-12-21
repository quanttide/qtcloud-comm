package handler

import (
	"encoding/json"
	"errors"
	"net/http"
	"strings"
	"time"

	"github.com/quanttide/quanttide-auth-toolkit/packages/go/pkg/identity"

	"github.com/quanttide/qtcloud-connect/provider/internal/domain"
	"github.com/quanttide/qtcloud-connect/provider/internal/storage"
)

const (
	maxMemoTitleLength  = 200
	maxMemoRequestBody  = 1 << 20 // 1MB：备忘正文是长邮件式陈述，给足体积
	maxMemoPageSize     = 100
	maxMemoParticipants = 100
	maxMemoMessageIDs   = 500
)

// MemoHandler 是备忘 API 处理器：读公开，写入需登录用户。
//
// 状态机 open → settled → archived 与「来源只追加、冻结不可改」由存储层保证，
// 处理器只做参数校验与错误换算。
type MemoHandler struct {
	storage *storage.Storage
	auth    *identity.Client
	authOff bool
}

// NewMemoHandler 创建新的备忘处理器。
func NewMemoHandler(s *storage.Storage, auth *identity.Client, authOff bool) *MemoHandler {
	return &MemoHandler{storage: s, auth: auth, authOff: authOff}
}

type createMemoRequest struct {
	Title            string   `json:"title"`
	Body             string   `json:"body"`
	Participants     []string `json:"participants"`
	SourceMessageIDs []string `json:"source_message_ids"`
}

type updateMemoRequest struct {
	Title string `json:"title"`
	Body  string `json:"body"`
}

type appendMessagesRequest struct {
	MessageIDs []string `json:"message_ids"`
}

type settleMemoRequest struct {
	Conclusion struct {
		Title       string `json:"title"`
		Description string `json:"description"`
	} `json:"conclusion"`
	Participants []string `json:"participants"`
	SettledBy    string   `json:"settled_by"`
	Body         string   `json:"body"`
}

type listMemosResponse struct {
	Items    []*domain.Memo `json:"items"`
	Total    int            `json:"total"`
	Page     int            `json:"page"`
	PageSize int            `json:"page_size"`
}

// lineageMessage 是血缘里的来源消息形状（比 Message 少 updated_at，对齐接口口径）。
type lineageMessage struct {
	ID        string    `json:"id"`
	Content   string    `json:"content"`
	Type      string    `json:"type"`
	CreatedAt time.Time `json:"created_at"`
}

type memoLineageResponse struct {
	MemoID         string            `json:"memo_id"`
	SourceMessages []lineageMessage  `json:"source_messages"`
	Consensus      *domain.Consensus `json:"consensus"`
	SettledAt      *time.Time        `json:"settled_at"`
	SettledBy      *string           `json:"settled_by"`
}

// CreateMemo 创建备忘；新建状态为 open。
func (h *MemoHandler) CreateMemo(w http.ResponseWriter, r *http.Request) {
	if _, ok := requireUser(h.auth, h.authOff, w, r); !ok {
		return
	}
	var req createMemoRequest
	if err := decodeMemoBody(w, r, &req); err != nil {
		writeError(w, "invalid request body", http.StatusBadRequest)
		return
	}
	title := strings.TrimSpace(req.Title)
	if title == "" {
		writeError(w, "title is required", http.StatusBadRequest)
		return
	}
	if len(title) > maxMemoTitleLength {
		writeError(w, "title is too long", http.StatusBadRequest)
		return
	}
	participants := normalizeIDs(req.Participants)
	if len(participants) > maxMemoParticipants {
		writeError(w, "too many participants", http.StatusBadRequest)
		return
	}
	messageIDs := normalizeIDs(req.SourceMessageIDs)
	if len(messageIDs) > maxMemoMessageIDs {
		writeError(w, "too many source_message_ids", http.StatusBadRequest)
		return
	}

	now := time.Now().UTC()
	memo := &domain.Memo{
		ID:               newID(),
		Title:            title,
		Body:             req.Body,
		Status:           domain.MemoStatusOpen,
		Participants:     participants,
		SourceMessageIDs: messageIDs,
		CreatedAt:        now,
		UpdatedAt:        now,
	}
	if err := h.storage.AddMemo(memo); err != nil {
		writeMemoError(w, err)
		return
	}
	writeJSON(w, memo, http.StatusCreated)
}

// ListMemos 列出备忘，可按状态过滤。
func (h *MemoHandler) ListMemos(w http.ResponseWriter, r *http.Request) {
	var status *string
	if raw := strings.TrimSpace(r.URL.Query().Get("status")); raw != "" {
		if raw != domain.MemoStatusOpen && raw != domain.MemoStatusSettled && raw != domain.MemoStatusArchived {
			writeError(w, "status must be open, settled or archived", http.StatusBadRequest)
			return
		}
		status = &raw
	}

	memos, err := h.storage.ListMemos(status)
	if err != nil {
		writeError(w, err.Error(), http.StatusInternalServerError)
		return
	}

	page := parsePositiveInt(r.URL.Query().Get("page"), 1)
	pageSize := parsePositiveInt(r.URL.Query().Get("page_size"), 20)
	if pageSize > maxMemoPageSize {
		pageSize = maxMemoPageSize
	}
	total := len(memos)
	start := pageStart(page, pageSize, total)
	end := start + pageSize
	if end > total {
		end = total
	}

	writeJSON(w, listMemosResponse{
		Items:    memos[start:end],
		Total:    total,
		Page:     page,
		PageSize: pageSize,
	}, http.StatusOK)
}

// GetMemo 获取备忘详情。
func (h *MemoHandler) GetMemo(w http.ResponseWriter, r *http.Request) {
	memo, err := h.storage.GetMemo(r.PathValue("id"))
	if err != nil {
		writeError(w, err.Error(), http.StatusInternalServerError)
		return
	}
	if memo == nil {
		writeError(w, "not found", http.StatusNotFound)
		return
	}
	writeJSON(w, memo, http.StatusOK)
}

// UpdateMemo 修改 open 备忘的标题与正文。
func (h *MemoHandler) UpdateMemo(w http.ResponseWriter, r *http.Request) {
	if _, ok := requireUser(h.auth, h.authOff, w, r); !ok {
		return
	}
	var req updateMemoRequest
	if err := decodeMemoBody(w, r, &req); err != nil {
		writeError(w, "invalid request body", http.StatusBadRequest)
		return
	}
	title := strings.TrimSpace(req.Title)
	if title == "" {
		writeError(w, "title is required", http.StatusBadRequest)
		return
	}
	if len(title) > maxMemoTitleLength {
		writeError(w, "title is too long", http.StatusBadRequest)
		return
	}

	memo, err := h.storage.UpdateMemo(r.PathValue("id"), title, req.Body)
	if err != nil {
		writeMemoError(w, err)
		return
	}
	if memo == nil {
		writeError(w, "not found", http.StatusNotFound)
		return
	}
	writeJSON(w, memo, http.StatusOK)
}

// AppendMemoMessages 追加来源消息（只增不删）。
func (h *MemoHandler) AppendMemoMessages(w http.ResponseWriter, r *http.Request) {
	if _, ok := requireUser(h.auth, h.authOff, w, r); !ok {
		return
	}
	var req appendMessagesRequest
	if err := decodeMemoBody(w, r, &req); err != nil {
		writeError(w, "invalid request body", http.StatusBadRequest)
		return
	}
	messageIDs := normalizeIDs(req.MessageIDs)
	if len(messageIDs) == 0 {
		writeError(w, "message_ids is required", http.StatusBadRequest)
		return
	}
	if len(messageIDs) > maxMemoMessageIDs {
		writeError(w, "too many message_ids", http.StatusBadRequest)
		return
	}

	memo, err := h.storage.AppendMemoMessages(r.PathValue("id"), messageIDs)
	if err != nil {
		writeMemoError(w, err)
		return
	}
	if memo == nil {
		writeError(w, "not found", http.StatusNotFound)
		return
	}
	writeJSON(w, memo, http.StatusOK)
}

// SettleMemo 标记共识：原子创建已确认共识并冻结备忘。
func (h *MemoHandler) SettleMemo(w http.ResponseWriter, r *http.Request) {
	if _, ok := requireUser(h.auth, h.authOff, w, r); !ok {
		return
	}
	var req settleMemoRequest
	if err := decodeMemoBody(w, r, &req); err != nil {
		writeError(w, "invalid request body", http.StatusBadRequest)
		return
	}
	settledBy := strings.TrimSpace(req.SettledBy)
	if settledBy == "" {
		writeError(w, "settled_by is required", http.StatusBadRequest)
		return
	}
	title := strings.TrimSpace(req.Conclusion.Title)
	if title == "" {
		writeError(w, "conclusion.title is required", http.StatusBadRequest)
		return
	}
	if len(title) > maxConsensusTitleLength {
		writeError(w, "conclusion.title is too long", http.StatusBadRequest)
		return
	}
	description := strings.TrimSpace(req.Conclusion.Description)
	if len(description) > maxConsensusDescriptionLength {
		writeError(w, "conclusion.description is too long", http.StatusBadRequest)
		return
	}

	// body 省略时由结论生成：优先取描述，描述为空时退回标题。
	body := req.Body
	if strings.TrimSpace(body) == "" {
		body = description
		if body == "" {
			body = title
		}
	}

	now := time.Now().UTC()
	consensus := &domain.Consensus{
		ID:          newID(),
		Title:       title,
		Description: description,
		Status:      "confirmed",
		CreatedAt:   now,
		UpdatedAt:   now,
	}
	// 省略 participants 时保留原有参与人；显式传空数组则清空。
	var settleParticipants []string
	if req.Participants != nil {
		settleParticipants = normalizeIDs(req.Participants)
		if len(settleParticipants) > maxMemoParticipants {
			writeError(w, "too many participants", http.StatusBadRequest)
			return
		}
	}

	memo, err := h.storage.SettleMemo(r.PathValue("id"), consensus, settleParticipants, settledBy, body)
	if err != nil {
		writeMemoError(w, err)
		return
	}
	if memo == nil {
		writeError(w, "not found", http.StatusNotFound)
		return
	}
	writeJSON(w, memo, http.StatusOK)
}

// ArchiveMemo 归档 settled 备忘，归档后全部字段只读。
func (h *MemoHandler) ArchiveMemo(w http.ResponseWriter, r *http.Request) {
	if _, ok := requireUser(h.auth, h.authOff, w, r); !ok {
		return
	}
	memo, err := h.storage.ArchiveMemo(r.PathValue("id"))
	if err != nil {
		writeMemoError(w, err)
		return
	}
	if memo == nil {
		writeError(w, "not found", http.StatusNotFound)
		return
	}
	writeJSON(w, memo, http.StatusOK)
}

// GetMemoLineage 追溯血缘：来源消息 → 共识。
func (h *MemoHandler) GetMemoLineage(w http.ResponseWriter, r *http.Request) {
	memo, err := h.storage.GetMemo(r.PathValue("id"))
	if err != nil {
		writeError(w, err.Error(), http.StatusInternalServerError)
		return
	}
	if memo == nil {
		writeError(w, "not found", http.StatusNotFound)
		return
	}

	messages := make([]lineageMessage, 0, len(memo.SourceMessageIDs))
	for _, messageID := range memo.SourceMessageIDs {
		message, err := h.storage.GetMessage(messageID)
		if err != nil {
			writeError(w, err.Error(), http.StatusInternalServerError)
			return
		}
		if message == nil {
			continue
		}
		messages = append(messages, lineageMessage{
			ID:        message.ID,
			Content:   message.Content,
			Type:      message.Type,
			CreatedAt: message.CreatedAt,
		})
	}

	var consensus *domain.Consensus
	if memo.ConsensusID != nil {
		consensus, err = h.storage.GetConsensus(*memo.ConsensusID)
		if err != nil {
			writeError(w, err.Error(), http.StatusInternalServerError)
			return
		}
	}

	writeJSON(w, memoLineageResponse{
		MemoID:         memo.ID,
		SourceMessages: messages,
		Consensus:      consensus,
		SettledAt:      memo.SettledAt,
		SettledBy:      memo.SettledBy,
	}, http.StatusOK)
}

// decodeMemoBody 解请求体：限制体积并拒绝未知字段。
func decodeMemoBody(w http.ResponseWriter, r *http.Request, out any) error {
	r.Body = http.MaxBytesReader(w, r.Body, maxMemoRequestBody)
	dec := json.NewDecoder(r.Body)
	dec.DisallowUnknownFields()
	return dec.Decode(out)
}

// writeMemoError 把备忘存储层的错误语义换算成对外响应。
func writeMemoError(w http.ResponseWriter, err error) {
	switch {
	case errors.Is(err, storage.ErrMemoState):
		writeError(w, "memo state does not allow this change", http.StatusConflict)
	case errors.Is(err, storage.ErrMessageNotFound):
		writeError(w, "message not found", http.StatusNotFound)
	case errors.Is(err, storage.ErrMessageOwned):
		writeError(w, "message already belongs to another memo", http.StatusConflict)
	default:
		writeError(w, err.Error(), http.StatusInternalServerError)
	}
}

// normalizeIDs 去空白、去重、丢空串，保证输出是数组而不是 null。
func normalizeIDs(ids []string) []string {
	out := make([]string, 0, len(ids))
	seen := make(map[string]struct{}, len(ids))
	for _, id := range ids {
		trimmed := strings.TrimSpace(id)
		if trimmed == "" {
			continue
		}
		if _, ok := seen[trimmed]; ok {
			continue
		}
		seen[trimmed] = struct{}{}
		out = append(out, trimmed)
	}
	return out
}

// pageStart 计算分页起点：越界页回空切片。
func pageStart(page, pageSize, total int) int {
	totalPages := (total + pageSize - 1) / pageSize
	start := total
	if page <= totalPages {
		start = (page - 1) * pageSize
	}
	if total == 0 || start > total {
		start = total
	}
	return start
}
