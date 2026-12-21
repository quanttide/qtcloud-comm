package handler

import (
	"encoding/json"
	"errors"
	"net/http"
	"strings"

	"github.com/quanttide/quanttide-auth-toolkit/packages/go/pkg/identity"

	"github.com/quanttide/qtcloud-connect/provider/internal/domain"
	"github.com/quanttide/qtcloud-connect/provider/internal/storage"
)

const maxRelationTypeLength = 100

// ConsensusRelationHandler 是共识关系 API 处理器：读公开，写入需登录用户。
type ConsensusRelationHandler struct {
	storage *storage.Storage
	auth    *identity.Client
	authOff bool
}

// NewConsensusRelationHandler 创建新的共识关系处理器。
func NewConsensusRelationHandler(s *storage.Storage, auth *identity.Client, authOff bool) *ConsensusRelationHandler {
	return &ConsensusRelationHandler{storage: s, auth: auth, authOff: authOff}
}

type createConsensusRelationRequest struct {
	From         string `json:"from"`
	To           string `json:"to"`
	RelationType string `json:"relation_type"`
}

type consensusRelationListResponse struct {
	Items []*domain.ConsensusRelation `json:"items"`
	Total int                         `json:"total"`
}

// CreateConsensusRelation 创建共识之间的关系。
func (h *ConsensusRelationHandler) CreateConsensusRelation(w http.ResponseWriter, r *http.Request) {
	if _, ok := requireUser(h.auth, h.authOff, w, r); !ok {
		return
	}
	var req createConsensusRelationRequest
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		writeError(w, "invalid request body", http.StatusBadRequest)
		return
	}
	req.From = strings.TrimSpace(req.From)
	req.To = strings.TrimSpace(req.To)
	req.RelationType = strings.TrimSpace(req.RelationType)
	if req.From == "" || req.To == "" || req.RelationType == "" {
		writeError(w, "from, to and relation_type are required", http.StatusBadRequest)
		return
	}
	if len(req.RelationType) > maxRelationTypeLength {
		writeError(w, "relation_type is too long", http.StatusBadRequest)
		return
	}

	relation := &domain.ConsensusRelation{
		ID:           newID(),
		From:         req.From,
		To:           req.To,
		RelationType: req.RelationType,
	}
	if err := h.storage.AddConsensusRelation(relation); err != nil {
		if errors.Is(err, storage.ErrConsensusGraphEdge) {
			writeError(w, "relation endpoints must reference existing distinct consensuses", http.StatusBadRequest)
			return
		}
		writeError(w, err.Error(), http.StatusInternalServerError)
		return
	}
	writeJSON(w, relation, http.StatusCreated)
}

// GetConsensusRelation 获取共识关系。
func (h *ConsensusRelationHandler) GetConsensusRelation(w http.ResponseWriter, r *http.Request) {
	relation, err := h.storage.GetConsensusRelation(r.PathValue("id"))
	if err != nil {
		writeError(w, err.Error(), http.StatusInternalServerError)
		return
	}
	if relation == nil {
		writeError(w, "not found", http.StatusNotFound)
		return
	}
	writeJSON(w, relation, http.StatusOK)
}

// DeleteConsensusRelation 删除共识关系并清理图内引用。
func (h *ConsensusRelationHandler) DeleteConsensusRelation(w http.ResponseWriter, r *http.Request) {
	if _, ok := requireUser(h.auth, h.authOff, w, r); !ok {
		return
	}
	relation, err := h.storage.GetConsensusRelation(r.PathValue("id"))
	if err != nil {
		writeError(w, err.Error(), http.StatusInternalServerError)
		return
	}
	if relation == nil {
		writeError(w, "not found", http.StatusNotFound)
		return
	}
	if err := h.storage.RemoveConsensusRelation(relation.ID); err != nil {
		writeError(w, err.Error(), http.StatusInternalServerError)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

// ListConsensusRelations 列出某个共识相关的关系。
func (h *ConsensusRelationHandler) ListConsensusRelations(w http.ResponseWriter, r *http.Request) {
	direction := r.URL.Query().Get("direction")
	if direction != "" && direction != "all" && direction != "incoming" && direction != "outgoing" {
		writeError(w, "direction must be all, incoming or outgoing", http.StatusBadRequest)
		return
	}
	relations, err := h.storage.ListConsensusRelations(
		r.PathValue("id"),
		direction,
		strings.TrimSpace(r.URL.Query().Get("relation_type")),
	)
	if err != nil {
		writeError(w, err.Error(), http.StatusInternalServerError)
		return
	}
	writeJSON(w, consensusRelationListResponse{Items: relations, Total: len(relations)}, http.StatusOK)
}
