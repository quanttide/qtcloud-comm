package handler

import (
	"net/http"

	"github.com/quanttide/quanttide-auth-toolkit/packages/go/pkg/identity"

	"github.com/quanttide/qtcloud-connect/provider/internal/storage"
)

// Register 在 mux 上按资源组注册全部路由：消息、共识、共识关系、共识图、备忘。
//
// 读公开，写入一律要身份云凭据（Authorization: Bearer，JWT 或 PAT）。
func Register(mux *http.ServeMux, s *storage.Storage, auth *identity.Client) {
	// 创建处理器
	messageHandler := NewMessageHandler(s, auth)
	consensusHandler := NewConsensusHandler(s, auth)
	relationHandler := NewConsensusRelationHandler(s, auth)
	graphHandler := NewConsensusGraphHandler(s, auth)
	memoHandler := NewMemoHandler(s, auth)

	// 消息 API：发消息与查看消息都要登录，只能看自己参与的消息。
	mux.HandleFunc("POST /messages", messageHandler.CreateMessage)
	mux.HandleFunc("GET /messages", messageHandler.ListMessages)
	mux.HandleFunc("GET /messages/{id}", messageHandler.GetMessage)

	// 共识 API
	mux.HandleFunc("POST /consensuses", consensusHandler.CreateConsensus)
	mux.HandleFunc("GET /consensuses", consensusHandler.ListConsensuses)
	mux.HandleFunc("GET /consensuses/{id}", consensusHandler.GetConsensus)
	mux.HandleFunc("PUT /consensuses/{id}", consensusHandler.UpdateConsensus)
	mux.HandleFunc("POST /consensuses/confirm", consensusHandler.ConfirmConsensus)
	mux.HandleFunc("POST /consensuses/deprecate", consensusHandler.DeprecateConsensus)

	// 共识关系 API
	mux.HandleFunc("POST /consensus-relations", relationHandler.CreateConsensusRelation)
	mux.HandleFunc("GET /consensus-relations/{id}", relationHandler.GetConsensusRelation)
	mux.HandleFunc("DELETE /consensus-relations/{id}", relationHandler.DeleteConsensusRelation)
	mux.HandleFunc("GET /consensuses/{id}/relations", relationHandler.ListConsensusRelations)

	// 共识图 API
	mux.HandleFunc("POST /consensus-graphs", graphHandler.CreateConsensusGraph)
	mux.HandleFunc("GET /consensus-graphs", graphHandler.ListConsensusGraphs)
	mux.HandleFunc("GET /consensus-graphs/{id}", graphHandler.GetConsensusGraph)
	mux.HandleFunc("PUT /consensus-graphs/{id}", graphHandler.UpdateConsensusGraph)
	mux.HandleFunc("POST /consensus-graphs/{id}/nodes", graphHandler.AddConsensusGraphNode)
	mux.HandleFunc("DELETE /consensus-graphs/{id}/nodes/{consensus_id}", graphHandler.RemoveConsensusGraphNode)
	mux.HandleFunc("PUT /consensus-graphs/{id}/nodes/{consensus_id}/position", graphHandler.UpdateConsensusGraphNodePosition)
	mux.HandleFunc("POST /consensus-graphs/{id}/relations", graphHandler.CreateConsensusGraphRelation)
	mux.HandleFunc("POST /consensus-graphs/{id}/edges", graphHandler.AddConsensusGraphEdge)
	mux.HandleFunc("DELETE /consensus-graphs/{id}/edges/{relation_id}", graphHandler.RemoveConsensusGraphEdge)

	// 备忘 API
	mux.HandleFunc("POST /memos", memoHandler.CreateMemo)
	mux.HandleFunc("GET /memos", memoHandler.ListMemos)
	mux.HandleFunc("GET /memos/{id}", memoHandler.GetMemo)
	mux.HandleFunc("PUT /memos/{id}", memoHandler.UpdateMemo)
	mux.HandleFunc("POST /memos/{id}/messages", memoHandler.AppendMemoMessages)
	mux.HandleFunc("POST /memos/{id}/settle", memoHandler.SettleMemo)
	mux.HandleFunc("POST /memos/{id}/archive", memoHandler.ArchiveMemo)
	mux.HandleFunc("GET /memos/{id}/lineage", memoHandler.GetMemoLineage)
}
