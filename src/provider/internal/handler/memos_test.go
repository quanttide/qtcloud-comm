package handler

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/quanttide/quanttide-auth-toolkit/packages/go/pkg/identity"

	"github.com/quanttide/qtcloud-connect/provider/internal/domain"
	"github.com/quanttide/qtcloud-connect/provider/internal/storage"
)

// seedMessage 往存储里播一条消息，供备忘引用。
func seedMessage(t *testing.T, s *storage.Storage, id, content string) {
	t.Helper()

	err := s.AddMessage(&domain.Message{
		ID:        id,
		Content:   content,
		Type:      "user",
		CreatedAt: time.Date(2026, time.August, 24, 1, 17, 0, 0, time.UTC),
	})
	if err != nil {
		t.Fatalf("seed message %s: %v", id, err)
	}
}

type memoResponse struct {
	ID               string   `json:"id"`
	Title            string   `json:"title"`
	Body             string   `json:"body"`
	Status           string   `json:"status"`
	ConsensusID      *string  `json:"consensus_id"`
	Participants     []string `json:"participants"`
	SourceMessageIDs []string `json:"source_message_ids"`
	SettledAt        *string  `json:"settled_at"`
	SettledBy        *string  `json:"settled_by"`
	CreatedAt        string   `json:"created_at"`
	UpdatedAt        string   `json:"updated_at"`
}

func decodeMemo(t *testing.T, rec *httptest.ResponseRecorder) memoResponse {
	t.Helper()

	var memo memoResponse
	if err := json.Unmarshal(rec.Body.Bytes(), &memo); err != nil {
		t.Fatalf("decode memo: %v, body = %s", err, rec.Body.String())
	}
	return memo
}

// 覆盖备忘从创建到归档的完整过程：创建、改稿、追加来源、收口、追溯、归档。
func TestMemoLifecycleFollowsDoc(t *testing.T) {
	s, router := newTestEnv(t, nil, true)
	seedMessage(t, s, "msg-1", "支付失败的时候，用户应该能一键重试。")
	seedMessage(t, s, "msg-2", "重试按钮别覆盖原有状态。")

	create := doJSON(t, router, http.MethodPost, "/memos", map[string]any{
		"title":              "支付超时处理方案",
		"participants":       []string{"user-laozhang", "user-xiaolin"},
		"source_message_ids": []string{"msg-1"},
	})
	if create.Code != http.StatusCreated {
		t.Fatalf("POST /memos status = %d, body = %s", create.Code, create.Body.String())
	}
	memo := decodeMemo(t, create)
	if memo.ID == "" || memo.Status != domain.MemoStatusOpen {
		t.Fatalf("created memo = %+v", memo)
	}
	if memo.ConsensusID != nil || memo.SettledAt != nil || memo.SettledBy != nil {
		t.Fatalf("新建备忘不应带冻结字段: %+v", memo)
	}
	if len(memo.Participants) != 2 || len(memo.SourceMessageIDs) != 1 || memo.Body != "" {
		t.Fatalf("created memo fields = %+v", memo)
	}

	list := doJSON(t, router, http.MethodGet, "/memos", nil)
	if list.Code != http.StatusOK {
		t.Fatalf("GET /memos status = %d, body = %s", list.Code, list.Body.String())
	}
	var listed struct {
		Items    []memoResponse `json:"items"`
		Total    int            `json:"total"`
		Page     int            `json:"page"`
		PageSize int            `json:"page_size"`
	}
	if err := json.Unmarshal(list.Body.Bytes(), &listed); err != nil {
		t.Fatalf("decode memo list: %v", err)
	}
	if listed.Total != 1 || listed.Page != 1 || listed.PageSize != 20 || len(listed.Items) != 1 {
		t.Fatalf("memo list wrapper = %+v", listed)
	}

	get := doJSON(t, router, http.MethodGet, "/memos/"+memo.ID, nil)
	if get.Code != http.StatusOK {
		t.Fatalf("GET /memos/{id} status = %d, body = %s", get.Code, get.Body.String())
	}

	updated := doJSON(t, router, http.MethodPut, "/memos/"+memo.ID, map[string]any{
		"title": "支付超时处理方案（修订）",
		"body":  "现行超时处理以方案一为准。",
	})
	if updated.Code != http.StatusOK {
		t.Fatalf("PUT /memos/{id} status = %d, body = %s", updated.Code, updated.Body.String())
	}
	updatedMemo := decodeMemo(t, updated)
	if updatedMemo.Title != "支付超时处理方案（修订）" || updatedMemo.Body != "现行超时处理以方案一为准。" {
		t.Fatalf("updated memo = %+v", updatedMemo)
	}

	appended := doJSON(t, router, http.MethodPost, "/memos/"+memo.ID+"/messages", map[string]any{
		"message_ids": []string{"msg-2"},
	})
	if appended.Code != http.StatusOK {
		t.Fatalf("POST /memos/{id}/messages status = %d, body = %s", appended.Code, appended.Body.String())
	}
	appendedMemo := decodeMemo(t, appended)
	if len(appendedMemo.SourceMessageIDs) != 2 {
		t.Fatalf("source_message_ids = %v", appendedMemo.SourceMessageIDs)
	}

	missingMessage := doJSON(t, router, http.MethodPost, "/memos/"+memo.ID+"/messages", map[string]any{
		"message_ids": []string{"msg-missing"},
	})
	if missingMessage.Code != http.StatusNotFound {
		t.Fatalf("append unknown message status = %d, body = %s", missingMessage.Code, missingMessage.Body.String())
	}

	settled := doJSON(t, router, http.MethodPost, "/memos/"+memo.ID+"/settle", map[string]any{
		"conclusion": map[string]string{
			"title":       "支付超时处理采用方案一",
			"description": "方案一改动小、风险可控，团队一致同意采用。",
		},
		"settled_by": "user-xiaolin",
	})
	if settled.Code != http.StatusOK {
		t.Fatalf("POST /memos/{id}/settle status = %d, body = %s", settled.Code, settled.Body.String())
	}
	settledMemo := decodeMemo(t, settled)
	if settledMemo.Status != domain.MemoStatusSettled || settledMemo.ConsensusID == nil {
		t.Fatalf("settled memo = %+v", settledMemo)
	}
	if settledMemo.Body != "方案一改动小、风险可控，团队一致同意采用。" {
		t.Fatalf("settle 未由结论生成 body: %q", settledMemo.Body)
	}
	if settledMemo.SettledBy == nil || *settledMemo.SettledBy != "user-xiaolin" || settledMemo.SettledAt == nil {
		t.Fatalf("settled audit fields = %+v", settledMemo)
	}
	// 省略 participants 时保留原有参与人。
	if len(settledMemo.Participants) != 2 {
		t.Fatalf("settle 改动了原有参与人: %v", settledMemo.Participants)
	}

	lineage := doJSON(t, router, http.MethodGet, "/memos/"+memo.ID+"/lineage", nil)
	if lineage.Code != http.StatusOK {
		t.Fatalf("GET /memos/{id}/lineage status = %d, body = %s", lineage.Code, lineage.Body.String())
	}
	var lineageValue struct {
		MemoID         string            `json:"memo_id"`
		SourceMessages []lineageMessage  `json:"source_messages"`
		Consensus      *domain.Consensus `json:"consensus"`
		SettledAt      *string           `json:"settled_at"`
		SettledBy      *string           `json:"settled_by"`
	}
	if err := json.Unmarshal(lineage.Body.Bytes(), &lineageValue); err != nil {
		t.Fatalf("decode lineage: %v", err)
	}
	if lineageValue.MemoID != memo.ID || len(lineageValue.SourceMessages) != 2 {
		t.Fatalf("lineage = %+v", lineageValue)
	}
	if lineageValue.Consensus == nil || lineageValue.Consensus.Status != "confirmed" || lineageValue.Consensus.ID != *settledMemo.ConsensusID {
		t.Fatalf("lineage consensus = %+v", lineageValue.Consensus)
	}
	if lineageValue.SettledBy == nil || *lineageValue.SettledBy != "user-xiaolin" {
		t.Fatalf("lineage settled_by = %+v", lineageValue.SettledBy)
	}

	// settled 后冻结：改稿、追加来源、重复 settle 都是 409。
	if rec := doJSON(t, router, http.MethodPut, "/memos/"+memo.ID, map[string]any{"title": "冻结后改稿"}); rec.Code != http.StatusConflict {
		t.Fatalf("PUT settled memo status = %d, body = %s", rec.Code, rec.Body.String())
	}
	if rec := doJSON(t, router, http.MethodPost, "/memos/"+memo.ID+"/messages", map[string]any{
		"message_ids": []string{"msg-1"},
	}); rec.Code != http.StatusConflict {
		t.Fatalf("append after settle status = %d, body = %s", rec.Code, rec.Body.String())
	}
	if rec := doJSON(t, router, http.MethodPost, "/memos/"+memo.ID+"/settle", map[string]any{
		"conclusion": map[string]string{"title": "重复收口"},
		"settled_by": "user-xiaolin",
	}); rec.Code != http.StatusConflict {
		t.Fatalf("settle settled memo status = %d, body = %s", rec.Code, rec.Body.String())
	}

	archived := doJSON(t, router, http.MethodPost, "/memos/"+memo.ID+"/archive", nil)
	if archived.Code != http.StatusOK {
		t.Fatalf("POST /memos/{id}/archive status = %d, body = %s", archived.Code, archived.Body.String())
	}
	archivedMemo := decodeMemo(t, archived)
	if archivedMemo.Status != domain.MemoStatusArchived {
		t.Fatalf("archived memo = %+v", archivedMemo)
	}
	if rec := doJSON(t, router, http.MethodPut, "/memos/"+memo.ID, map[string]any{"title": "归档后改稿"}); rec.Code != http.StatusConflict {
		t.Fatalf("PUT archived memo status = %d, body = %s", rec.Code, rec.Body.String())
	}
}

// 同一条消息不得同时属于多条备忘。
func TestMemoRejectsMessageOwnedByAnotherMemo(t *testing.T) {
	s, router := newTestEnv(t, nil, true)
	seedMessage(t, s, "msg-1", "唯一的来源消息")

	first := doJSON(t, router, http.MethodPost, "/memos", map[string]any{
		"title":              "第一条备忘",
		"source_message_ids": []string{"msg-1"},
	})
	if first.Code != http.StatusCreated {
		t.Fatalf("create first memo status = %d, body = %s", first.Code, first.Body.String())
	}

	second := doJSON(t, router, http.MethodPost, "/memos", map[string]any{
		"title":              "第二条备忘",
		"source_message_ids": []string{"msg-1"},
	})
	if second.Code != http.StatusConflict {
		t.Fatalf("create memo with owned message status = %d, body = %s", second.Code, second.Body.String())
	}

	solo := doJSON(t, router, http.MethodPost, "/memos", map[string]any{"title": "第三条备忘"})
	if solo.Code != http.StatusCreated {
		t.Fatalf("create solo memo status = %d, body = %s", solo.Code, solo.Body.String())
	}
	soloMemo := decodeMemo(t, solo)

	appendOwned := doJSON(t, router, http.MethodPost, "/memos/"+soloMemo.ID+"/messages", map[string]any{
		"message_ids": []string{"msg-1"},
	})
	if appendOwned.Code != http.StatusConflict {
		t.Fatalf("append owned message status = %d, body = %s", appendOwned.Code, appendOwned.Body.String())
	}
}

// 只允许 open 归档之外的状态操作：归档 open 备忘是 409。
func TestMemoArchiveRequiresSettledState(t *testing.T) {
	_, router := newTestEnv(t, nil, true)

	created := doJSON(t, router, http.MethodPost, "/memos", map[string]any{"title": "未收口备忘"})
	if created.Code != http.StatusCreated {
		t.Fatalf("create memo status = %d, body = %s", created.Code, created.Body.String())
	}
	memo := decodeMemo(t, created)

	if rec := doJSON(t, router, http.MethodPost, "/memos/"+memo.ID+"/archive", nil); rec.Code != http.StatusConflict {
		t.Fatalf("archive open memo status = %d, body = %s", rec.Code, rec.Body.String())
	}

	openLineage := doJSON(t, router, http.MethodGet, "/memos/"+memo.ID+"/lineage", nil)
	if openLineage.Code != http.StatusOK {
		t.Fatalf("open memo lineage status = %d, body = %s", openLineage.Code, openLineage.Body.String())
	}
	var lineageValue struct {
		SourceMessages []lineageMessage `json:"source_messages"`
		Consensus      *struct {
			ID string `json:"id"`
		} `json:"consensus"`
	}
	if err := json.Unmarshal(openLineage.Body.Bytes(), &lineageValue); err != nil {
		t.Fatalf("decode open lineage: %v", err)
	}
	if lineageValue.SourceMessages == nil || lineageValue.Consensus != nil {
		t.Fatalf("未收口血缘 = %+v", lineageValue)
	}
}

// 参数校验与状态过滤。
func TestMemoValidatesRequestAndFiltersStatus(t *testing.T) {
	s, router := newTestEnv(t, nil, true)
	seedMessage(t, s, "msg-1", "来源")

	if rec := doJSON(t, router, http.MethodPost, "/memos", map[string]any{"body": "缺标题"}); rec.Code != http.StatusBadRequest {
		t.Fatalf("create without title status = %d, body = %s", rec.Code, rec.Body.String())
	}
	if rec := doJSON(t, router, http.MethodGet, "/memos?status=unknown", nil); rec.Code != http.StatusBadRequest {
		t.Fatalf("invalid status filter status = %d, body = %s", rec.Code, rec.Body.String())
	}
	if rec := doJSON(t, router, http.MethodPost, "/memos", map[string]any{
		"title":              "缺来源消息字段",
		"source_message_ids": []string{"msg-missing"},
	}); rec.Code != http.StatusNotFound {
		t.Fatalf("create with unknown message status = %d, body = %s", rec.Code, rec.Body.String())
	}

	created := doJSON(t, router, http.MethodPost, "/memos", map[string]any{"title": "状态过滤"})
	memo := decodeMemo(t, created)

	if rec := doJSON(t, router, http.MethodPost, "/memos/"+memo.ID+"/settle", map[string]any{
		"conclusion": map[string]string{"title": "收口"},
	}); rec.Code != http.StatusBadRequest {
		t.Fatalf("settle without settled_by status = %d, body = %s", rec.Code, rec.Body.String())
	}

	if rec := doJSON(t, router, http.MethodPost, "/memos/"+memo.ID+"/settle", map[string]any{
		"conclusion": map[string]string{"title": "收口"},
		"settled_by": "user-xiaolin",
	}); rec.Code != http.StatusOK {
		t.Fatalf("settle memo status = %d, body = %s", rec.Code, rec.Body.String())
	}

	open := doJSON(t, router, http.MethodGet, "/memos?status=open", nil)
	var openList struct {
		Total int `json:"total"`
	}
	if err := json.Unmarshal(open.Body.Bytes(), &openList); err != nil {
		t.Fatalf("decode open list: %v", err)
	}
	if openList.Total != 0 {
		t.Fatalf("open total = %d", openList.Total)
	}

	settled := doJSON(t, router, http.MethodGet, "/memos?status=settled", nil)
	var settledList struct {
		Total    int `json:"total"`
		PageSize int `json:"page_size"`
	}
	if err := json.Unmarshal(settled.Body.Bytes(), &settledList); err != nil {
		t.Fatalf("decode settled list: %v", err)
	}
	if settledList.Total != 1 {
		t.Fatalf("settled total = %d", settledList.Total)
	}

	capped := doJSON(t, router, http.MethodGet, "/memos?page_size=9223372036854775807", nil)
	var cappedList struct {
		PageSize int `json:"page_size"`
	}
	if err := json.Unmarshal(capped.Body.Bytes(), &cappedList); err != nil {
		t.Fatalf("decode capped list: %v", err)
	}
	if cappedList.PageSize != maxMemoPageSize {
		t.Fatalf("page_size cap = %d", cappedList.PageSize)
	}
}

// 备忘写入同样受登录约束。
func TestMemoWriteRequiresLoginWhenAuthEnabled(t *testing.T) {
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path != "/userinfo" || r.Header.Get("Authorization") != "Bearer user-token" {
			w.WriteHeader(http.StatusUnauthorized)
			_, _ = w.Write([]byte(`{"error":"invalid_token"}`))
			return
		}
		_, _ = w.Write([]byte(`{"sub":"u1","username":"tester"}`))
	}))
	t.Cleanup(srv.Close)

	_, router := newTestEnv(t, identity.New(srv.URL), false)

	unauthorized := doJSON(t, router, http.MethodPost, "/memos", map[string]any{"title": "未授权备忘"})
	if unauthorized.Code != http.StatusUnauthorized {
		t.Fatalf("unauthorized memo create status = %d, body = %s", unauthorized.Code, unauthorized.Body.String())
	}
	if unauthorized.Header().Get("WWW-Authenticate") == "" {
		t.Fatal("WWW-Authenticate header is empty")
	}

	authorized := doJSONWithHeaders(t, router, http.MethodPost, "/memos", map[string]any{"title": "授权备忘"}, map[string]string{
		"Authorization": "Bearer user-token",
	})
	if authorized.Code != http.StatusCreated {
		t.Fatalf("authorized memo create status = %d, body = %s", authorized.Code, authorized.Body.String())
	}

	// 读接口公开。
	if rec := doJSON(t, router, http.MethodGet, "/memos", nil); rec.Code != http.StatusOK {
		t.Fatalf("public memo list status = %d, body = %s", rec.Code, rec.Body.String())
	}
}
