package handler

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/quanttide/quanttide-auth-toolkit/packages/go/pkg/identity"

	"github.com/quanttide/qtcloud-connect/provider/internal/domain"
)

const (
	aliceToken = "alice-token"
	bobToken   = "bob-token"
	carolToken = "carol-token"
)

type messageResponse struct {
	ID         string   `json:"id"`
	Content    string   `json:"content"`
	Type       string   `json:"type"`
	Sender     string   `json:"sender"`
	Recipients []string `json:"recipients"`
	CreatedAt  string   `json:"created_at"`
	UpdatedAt  *string  `json:"updated_at"`
}

func newMessageIdentity(t *testing.T) *identity.Client {
	t.Helper()

	users := map[string]struct {
		sub      string
		username string
	}{
		aliceToken: {sub: "u-alice", username: "alice"},
		bobToken:   {sub: "u-bob", username: "bob"},
		carolToken: {sub: "u-carol", username: "carol"},
	}

	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path != "/userinfo" {
			w.WriteHeader(http.StatusUnauthorized)
			return
		}
		token, ok := identity.Bearer(r.Header.Get("Authorization"))
		user, found := users[token]
		if !ok || !found {
			w.WriteHeader(http.StatusUnauthorized)
			_, _ = w.Write([]byte(`{"error":"invalid_token"}`))
			return
		}
		_, _ = w.Write([]byte(`{"sub":"` + user.sub + `","username":"` + user.username + `"}`))
	}))
	t.Cleanup(srv.Close)

	return identity.New(srv.URL)
}

func messageHeaders(token string) map[string]string {
	return map[string]string{"Authorization": "Bearer " + token}
}

func decodeMessages(t *testing.T, body []byte) []messageResponse {
	t.Helper()

	var messages []messageResponse
	if err := json.Unmarshal(body, &messages); err != nil {
		t.Fatalf("decode messages: %v, body = %s", err, body)
	}
	return messages
}

func TestMessageSendAndInboxVisibility(t *testing.T) {
	s, router := newTestEnv(t, newMessageIdentity(t))

	// 没有收发人的历史消息对所有登录用户可见。
	if err := s.AddMessage(&domain.Message{
		ID:        "msg-legacy",
		Content:   "历史消息",
		Type:      "system",
		CreatedAt: time.Date(2026, time.August, 24, 1, 17, 0, 0, time.UTC),
	}); err != nil {
		t.Fatalf("seed legacy message: %v", err)
	}

	create := doJSONWithHeaders(t, router, http.MethodPost, "/messages", map[string]any{
		"content":    "支付失败的时候，用户应该能一键重试。",
		"recipients": []string{"bob"},
	}, messageHeaders(aliceToken))
	if create.Code != http.StatusCreated {
		t.Fatalf("POST /messages status = %d, body = %s", create.Code, create.Body.String())
	}

	var created messageResponse
	if err := json.Unmarshal(create.Body.Bytes(), &created); err != nil {
		t.Fatalf("decode created message: %v", err)
	}
	if created.ID == "" || created.Sender != "alice" {
		t.Fatalf("created message = %+v", created)
	}
	if created.Type != "user" || len(created.Recipients) != 1 || created.Recipients[0] != "bob" {
		t.Fatalf("created message fields = %+v", created)
	}

	bobList := doJSONWithHeaders(t, router, http.MethodGet, "/messages", nil, messageHeaders(bobToken))
	if bobList.Code != http.StatusOK {
		t.Fatalf("bob GET /messages status = %d, body = %s", bobList.Code, bobList.Body.String())
	}
	bobMessages := decodeMessages(t, bobList.Body.Bytes())
	if len(bobMessages) != 2 {
		t.Fatalf("bob sees %d messages, want 2", len(bobMessages))
	}

	carolList := doJSONWithHeaders(t, router, http.MethodGet, "/messages", nil, messageHeaders(carolToken))
	if carolList.Code != http.StatusOK {
		t.Fatalf("carol GET /messages status = %d, body = %s", carolList.Code, carolList.Body.String())
	}
	carolMessages := decodeMessages(t, carolList.Body.Bytes())
	if len(carolMessages) != 1 || carolMessages[0].ID != "msg-legacy" {
		t.Fatalf("carol messages = %+v", carolMessages)
	}

	bobGet := doJSONWithHeaders(t, router, http.MethodGet, "/messages/"+created.ID, nil, messageHeaders(bobToken))
	if bobGet.Code != http.StatusOK {
		t.Fatalf("bob GET message status = %d, body = %s", bobGet.Code, bobGet.Body.String())
	}
	carolGet := doJSONWithHeaders(t, router, http.MethodGet, "/messages/"+created.ID, nil, messageHeaders(carolToken))
	if carolGet.Code != http.StatusNotFound {
		t.Fatalf("carol GET direct message status = %d, want 404", carolGet.Code)
	}

	anonList := doJSONAnon(t, router, http.MethodGet, "/messages", nil)
	if anonList.Code != http.StatusUnauthorized {
		t.Fatalf("anonymous GET /messages status = %d, want 401", anonList.Code)
	}
}

func TestMessageCreateValidatesInput(t *testing.T) {
	_, router := newTestEnv(t, newMessageIdentity(t))

	missingRecipients := doJSONWithHeaders(t, router, http.MethodPost, "/messages", map[string]any{
		"content": "没有收件人",
	}, messageHeaders(aliceToken))
	if missingRecipients.Code != http.StatusBadRequest {
		t.Fatalf("missing recipients status = %d, body = %s", missingRecipients.Code, missingRecipients.Body.String())
	}

	emptyContent := doJSONWithHeaders(t, router, http.MethodPost, "/messages", map[string]any{
		"content":    "   ",
		"recipients": []string{"bob"},
	}, messageHeaders(aliceToken))
	if emptyContent.Code != http.StatusBadRequest {
		t.Fatalf("empty content status = %d, body = %s", emptyContent.Code, emptyContent.Body.String())
	}

	anonCreate := doJSONAnon(t, router, http.MethodPost, "/messages", map[string]any{
		"content":    "匿名消息",
		"recipients": []string{"bob"},
	})
	if anonCreate.Code != http.StatusUnauthorized {
		t.Fatalf("anonymous POST /messages status = %d, want 401", anonCreate.Code)
	}
}
