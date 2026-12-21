// Package storage 是 qtcloud-connect 的持久层。
//
// 抽象与驱动来自 quanttide-core（storage）：file 给本地与 CI，oss 给生产。
// 集合仍按旧快照格式落盘——一个集合一个对象（{key}/{name}.json，内容是整集合
// 的 JSON 数组），读写走 storage 的对象面，数据形状与对象键都不变，已有正本
// 不需要迁移。
package storage

import (
	"encoding/json"
	"errors"
	"fmt"
	"sort"
	"strings"
	"sync"
	"time"

	corestorage "github.com/quanttide/quanttide-core-toolkit/packages/go/pkg/storage"
	_ "github.com/quanttide/quanttide-core-toolkit/packages/go/pkg/storage/oss"

	"github.com/quanttide/qtcloud-connect/provider/internal/domain"
)

var (
	ErrConsensusGraphCycle = errors.New("consensus graph edge would create a cycle")
	ErrConsensusGraphEdge  = errors.New("consensus graph edge is invalid")
	ErrConsensusImmutable  = errors.New("marked consensus is immutable")
	ErrMessageImmutable    = errors.New("message content is immutable")
	ErrMemoState           = errors.New("memo state does not allow this change")
	ErrMessageNotFound     = errors.New("message not found")
	ErrMessageOwned        = errors.New("message already belongs to another memo")
)

// Config 是持久层配置。Path 的语义随驱动变：file 是目录，oss 是桶名；Key 是 oss 的对象键前缀。
type Config struct {
	Driver string
	Path   string
	Key    string

	// 仅 oss 驱动使用，凭证按组织统一前缀 QTCLOUD_OSS_* 注入。
	Endpoint        string
	AccessKeyID     string
	AccessKeySecret string
}

// 集合名：一个集合存成一个对象（{key}/{name}.json）。
const (
	collectionMessages           = "messages"
	collectionConsensuses        = "consensuses"
	collectionRelations          = "relations"
	collectionConsensusRelations = "consensus_relations"
	collectionGraphs             = "consensus_graphs"
	collectionGraphNodes         = "consensus_graph_nodes"
	collectionGraphEdges         = "consensus_graph_edges"
	collectionMemos              = "memos"
)

// Storage 是数据存储层：接口按领域定，底层交给 quanttide-core 的 storage 驱动。
type Storage struct {
	mu  sync.RWMutex
	st  corestorage.Storage
	key string // oss 对象键前缀，file 驱动恒为空
}

// New 按驱动创建存储：file 给本地与 CI，oss 给生产（凭证走 QTCLOUD_OSS_*）。
// 未知驱动或未注册的驱动当场报错，不静默降级。
func New(cfg Config) (*Storage, error) {
	driver := strings.ToLower(strings.TrimSpace(cfg.Driver))
	switch driver {
	case "", "file":
		driver = "file"
	case "oss", "s3":
		driver = "oss"
	default:
		return nil, fmt.Errorf("storage: 未知驱动 %q（只支持 file / oss）", cfg.Driver)
	}

	key := cfg.Key
	if driver == "file" {
		// file 驱动按目录落盘，不接受对象键前缀——给了会让存量数据换位置。
		key = ""
	}

	st, err := corestorage.New(corestorage.Config{
		Driver:          driver,
		Path:            cfg.Path,
		Endpoint:        cfg.Endpoint,
		AccessKeyID:     cfg.AccessKeyID,
		AccessKeySecret: cfg.AccessKeySecret,
	})
	if err != nil {
		return nil, err
	}
	return &Storage{st: st, key: strings.Trim(key, "/")}, nil
}

// objectKey 把集合名映射成对象键：{key}/{name}.json。
func (s *Storage) objectKey(name string) string {
	if s.key == "" {
		return name + ".json"
	}
	return s.key + "/" + name + ".json"
}

// load 读一个集合；集合不存在或为空时保持零值。读失败一律报错，不吞成空。
func (s *Storage) load(name string, out any) error {
	data, err := s.st.GetObject(s.objectKey(name))
	if errors.Is(err, corestorage.ErrNotFound) {
		return nil
	}
	if err != nil {
		return fmt.Errorf("storage: read %s: %w", name, err)
	}
	if len(data) == 0 {
		return nil
	}
	if err := json.Unmarshal(data, out); err != nil {
		return fmt.Errorf("storage: parse %s: %w", name, err)
	}
	return nil
}

// save 整集合覆盖写。
func (s *Storage) save(name string, value any) error {
	data, err := json.MarshalIndent(value, "", "  ")
	if err != nil {
		return fmt.Errorf("storage: marshal %s: %w", name, err)
	}
	if err := s.st.PutObject(s.objectKey(name), data); err != nil {
		return fmt.Errorf("storage: write %s: %w", name, err)
	}
	return nil
}

// Close 释放存储资源。
func (s *Storage) Close() error { return s.st.Close() }

// graphNode 是图与共识的关联（含画布坐标）。
type graphNode struct {
	GraphID     string   `json:"graph_id"`
	ConsensusID string   `json:"consensus_id"`
	X           *float64 `json:"x,omitempty"`
	Y           *float64 `json:"y,omitempty"`
}

// graphEdge 是图与关系的关联。
type graphEdge struct {
	GraphID    string `json:"graph_id"`
	RelationID string `json:"relation_id"`
}

// ---------- 消息 ----------

// AddMessage 添加消息。
func (s *Storage) AddMessage(msg *domain.Message) error {
	s.mu.Lock()
	defer s.mu.Unlock()

	var messages []*domain.Message
	if err := s.load(collectionMessages, &messages); err != nil {
		return err
	}
	for _, existing := range messages {
		if existing.ID == msg.ID {
			return fmt.Errorf("storage: messages/%s: already exists", msg.ID)
		}
	}
	messages = append(messages, msg)
	return s.save(collectionMessages, messages)
}

// GetMessage 获取消息，不存在返回 nil。
func (s *Storage) GetMessage(id string) (*domain.Message, error) {
	s.mu.RLock()
	defer s.mu.RUnlock()

	var messages []*domain.Message
	if err := s.load(collectionMessages, &messages); err != nil {
		return nil, err
	}
	for _, msg := range messages {
		if msg.ID == id {
			return msg, nil
		}
	}
	return nil, nil
}

// ListMessages 列出所有消息（按创建时间）。
func (s *Storage) ListMessages() ([]*domain.Message, error) {
	s.mu.RLock()
	defer s.mu.RUnlock()

	var messages []*domain.Message
	if err := s.load(collectionMessages, &messages); err != nil {
		return nil, err
	}
	sort.SliceStable(messages, func(i, j int) bool {
		return messages[i].CreatedAt.Before(messages[j].CreatedAt)
	})
	return messages, nil
}

// UpdateMessage 拒绝更新消息内容：消息是沟通的原始记录。
func (s *Storage) UpdateMessage(id, content string) (*domain.Message, error) {
	return nil, ErrMessageImmutable
}

// ---------- 共识 ----------

// AddConsensus 添加共识。
func (s *Storage) AddConsensus(c *domain.Consensus) error {
	s.mu.Lock()
	defer s.mu.Unlock()

	var consensuses []*domain.Consensus
	if err := s.load(collectionConsensuses, &consensuses); err != nil {
		return err
	}
	for _, existing := range consensuses {
		if existing.ID == c.ID {
			return fmt.Errorf("storage: consensuses/%s: already exists", c.ID)
		}
	}
	consensuses = append(consensuses, c)
	return s.save(collectionConsensuses, consensuses)
}

// GetConsensus 获取共识，不存在返回 nil。
func (s *Storage) GetConsensus(id string) (*domain.Consensus, error) {
	s.mu.RLock()
	defer s.mu.RUnlock()
	return s.getConsensusLocked(id)
}

func (s *Storage) getConsensusLocked(id string) (*domain.Consensus, error) {
	var consensuses []*domain.Consensus
	if err := s.load(collectionConsensuses, &consensuses); err != nil {
		return nil, err
	}
	for _, c := range consensuses {
		if c.ID == id {
			return c, nil
		}
	}
	return nil, nil
}

// ListConsensuses 列出共识，可按状态过滤（按创建时间）。
func (s *Storage) ListConsensuses(status *string) ([]*domain.Consensus, error) {
	s.mu.RLock()
	defer s.mu.RUnlock()

	var consensuses []*domain.Consensus
	if err := s.load(collectionConsensuses, &consensuses); err != nil {
		return nil, err
	}
	out := make([]*domain.Consensus, 0, len(consensuses))
	for _, c := range consensuses {
		if status != nil && c.Status != *status {
			continue
		}
		out = append(out, c)
	}
	sort.SliceStable(out, func(i, j int) bool {
		return out[i].CreatedAt.Before(out[j].CreatedAt)
	})
	return out, nil
}

// UpdateConsensusStatus 更新共识状态。
func (s *Storage) UpdateConsensusStatus(id, status string) (*domain.Consensus, error) {
	s.mu.Lock()
	defer s.mu.Unlock()

	var consensuses []*domain.Consensus
	if err := s.load(collectionConsensuses, &consensuses); err != nil {
		return nil, err
	}
	for _, c := range consensuses {
		if c.ID != id {
			continue
		}
		c.Status = status
		c.UpdatedAt = time.Now()
		if err := s.save(collectionConsensuses, consensuses); err != nil {
			return nil, err
		}
		return c, nil
	}
	return nil, nil
}

// UpdateConsensus 更新共识标题与描述；已定稿的共识不许改。
func (s *Storage) UpdateConsensus(id, title, description string) (*domain.Consensus, error) {
	s.mu.Lock()
	defer s.mu.Unlock()

	var consensuses []*domain.Consensus
	if err := s.load(collectionConsensuses, &consensuses); err != nil {
		return nil, err
	}
	for _, c := range consensuses {
		if c.ID != id {
			continue
		}
		if c.Status != "proposed" {
			return nil, ErrConsensusImmutable
		}
		c.Title = title
		c.Description = description
		c.UpdatedAt = time.Now()
		if err := s.save(collectionConsensuses, consensuses); err != nil {
			return nil, err
		}
		return c, nil
	}
	return nil, nil
}

// ---------- 消息与共识的溯源关系 ----------

// AddRelation 添加关系。
func (s *Storage) AddRelation(r *domain.Relation) error {
	s.mu.Lock()
	defer s.mu.Unlock()

	var relations []*domain.Relation
	if err := s.load(collectionRelations, &relations); err != nil {
		return err
	}
	relations = append(relations, r)
	return s.save(collectionRelations, relations)
}

// RemoveRelation 删除关系。
func (s *Storage) RemoveRelation(id string) error {
	s.mu.Lock()
	defer s.mu.Unlock()

	var relations []*domain.Relation
	if err := s.load(collectionRelations, &relations); err != nil {
		return err
	}
	kept := make([]*domain.Relation, 0, len(relations))
	for _, r := range relations {
		if r.ID != id {
			kept = append(kept, r)
		}
	}
	if len(kept) == len(relations) {
		return nil
	}
	return s.save(collectionRelations, kept)
}

// GetRelationsForConsensus 获取共识的关系。
func (s *Storage) GetRelationsForConsensus(consensusID string) ([]*domain.Relation, error) {
	s.mu.RLock()
	defer s.mu.RUnlock()

	var relations []*domain.Relation
	if err := s.load(collectionRelations, &relations); err != nil {
		return nil, err
	}
	out := make([]*domain.Relation, 0)
	for _, r := range relations {
		if r.ConsensusID == consensusID {
			out = append(out, r)
		}
	}
	return out, nil
}

// GetRelationsForMessage 获取消息的关系。
func (s *Storage) GetRelationsForMessage(messageID string) ([]*domain.Relation, error) {
	s.mu.RLock()
	defer s.mu.RUnlock()

	var relations []*domain.Relation
	if err := s.load(collectionRelations, &relations); err != nil {
		return nil, err
	}
	out := make([]*domain.Relation, 0)
	for _, r := range relations {
		if r.MessageID == messageID {
			out = append(out, r)
		}
	}
	return out, nil
}

// ---------- 共识之间的关系 ----------

// AddConsensusRelation 添加共识之间的关系，拒绝自环与指向不存在的共识。
func (s *Storage) AddConsensusRelation(r *domain.ConsensusRelation) error {
	s.mu.Lock()
	defer s.mu.Unlock()

	if r.From == r.To || r.RelationType == "" {
		return ErrConsensusGraphEdge
	}
	from, err := s.getConsensusLocked(r.From)
	if err != nil {
		return err
	}
	to, err := s.getConsensusLocked(r.To)
	if err != nil {
		return err
	}
	if from == nil || to == nil {
		return ErrConsensusGraphEdge
	}

	var relations []*domain.ConsensusRelation
	if err := s.load(collectionConsensusRelations, &relations); err != nil {
		return err
	}
	relations = append(relations, r)
	return s.save(collectionConsensusRelations, relations)
}

// GetConsensusRelation 获取共识关系，不存在返回 nil。
func (s *Storage) GetConsensusRelation(id string) (*domain.ConsensusRelation, error) {
	s.mu.RLock()
	defer s.mu.RUnlock()
	return s.getConsensusRelationLocked(id)
}

func (s *Storage) getConsensusRelationLocked(id string) (*domain.ConsensusRelation, error) {
	var relations []*domain.ConsensusRelation
	if err := s.load(collectionConsensusRelations, &relations); err != nil {
		return nil, err
	}
	for _, r := range relations {
		if r.ID == id {
			return r, nil
		}
	}
	return nil, nil
}

// ListConsensusRelations 列出与共识有关的关系。
func (s *Storage) ListConsensusRelations(consensusID, direction, relationType string) ([]*domain.ConsensusRelation, error) {
	s.mu.RLock()
	defer s.mu.RUnlock()

	var relations []*domain.ConsensusRelation
	if err := s.load(collectionConsensusRelations, &relations); err != nil {
		return nil, err
	}
	out := make([]*domain.ConsensusRelation, 0, len(relations))
	for _, r := range relations {
		if consensusID != "" {
			switch direction {
			case "outgoing":
				if r.From != consensusID {
					continue
				}
			case "incoming":
				if r.To != consensusID {
					continue
				}
			default:
				if r.From != consensusID && r.To != consensusID {
					continue
				}
			}
		}
		if relationType != "" && r.RelationType != relationType {
			continue
		}
		out = append(out, r)
	}
	sort.SliceStable(out, func(i, j int) bool { return out[i].ID < out[j].ID })
	return out, nil
}

// RemoveConsensusRelation 删除共识关系及其图内引用。
func (s *Storage) RemoveConsensusRelation(id string) error {
	s.mu.Lock()
	defer s.mu.Unlock()

	var relations []*domain.ConsensusRelation
	if err := s.load(collectionConsensusRelations, &relations); err != nil {
		return err
	}
	kept := make([]*domain.ConsensusRelation, 0, len(relations))
	for _, r := range relations {
		if r.ID != id {
			kept = append(kept, r)
		}
	}
	if err := s.save(collectionConsensusRelations, kept); err != nil {
		return err
	}

	var edges []*graphEdge
	if err := s.load(collectionGraphEdges, &edges); err != nil {
		return err
	}
	keptEdges := make([]*graphEdge, 0, len(edges))
	for _, e := range edges {
		if e.RelationID != id {
			keptEdges = append(keptEdges, e)
		}
	}
	return s.save(collectionGraphEdges, keptEdges)
}

// ---------- 共识图 ----------

// AddConsensusGraph 添加共识图。
func (s *Storage) AddConsensusGraph(graph *domain.ConsensusGraph) error {
	s.mu.Lock()
	defer s.mu.Unlock()

	var graphs []*domain.ConsensusGraph
	if err := s.load(collectionGraphs, &graphs); err != nil {
		return err
	}
	graphs = append(graphs, &domain.ConsensusGraph{
		ID:          graph.ID,
		Name:        graph.Name,
		Description: graph.Description,
		CreatedAt:   graph.CreatedAt,
		UpdatedAt:   graph.UpdatedAt,
	})
	return s.save(collectionGraphs, graphs)
}

// UpdateConsensusGraph 更新共识图元数据。
func (s *Storage) UpdateConsensusGraph(id, name, description string) (*domain.ConsensusGraph, error) {
	s.mu.Lock()
	defer s.mu.Unlock()

	var graphs []*domain.ConsensusGraph
	if err := s.load(collectionGraphs, &graphs); err != nil {
		return nil, err
	}
	for _, g := range graphs {
		if g.ID != id {
			continue
		}
		g.Name = name
		g.Description = description
		g.UpdatedAt = time.Now().UTC()
		if err := s.save(collectionGraphs, graphs); err != nil {
			return nil, err
		}
		return s.getConsensusGraphLocked(id)
	}
	return nil, nil
}

// ListConsensusGraphs 列出共识图元数据（按创建时间）。
func (s *Storage) ListConsensusGraphs() ([]*domain.ConsensusGraph, error) {
	s.mu.RLock()
	defer s.mu.RUnlock()

	var graphs []*domain.ConsensusGraph
	if err := s.load(collectionGraphs, &graphs); err != nil {
		return nil, err
	}
	out := make([]*domain.ConsensusGraph, 0, len(graphs))
	for _, g := range graphs {
		out = append(out, &domain.ConsensusGraph{
			ID:            g.ID,
			Name:          g.Name,
			Description:   g.Description,
			Nodes:         make([]*domain.Consensus, 0),
			Edges:         make([]*domain.ConsensusRelation, 0),
			NodePositions: make(map[string]domain.ConsensusGraphNodePosition),
			CreatedAt:     g.CreatedAt,
			UpdatedAt:     g.UpdatedAt,
		})
	}
	sort.SliceStable(out, func(i, j int) bool { return out[i].CreatedAt.Before(out[j].CreatedAt) })
	return out, nil
}

// GetConsensusGraph 获取共识图完整内容，节点按拓扑顺序返回。
func (s *Storage) GetConsensusGraph(id string) (*domain.ConsensusGraph, error) {
	s.mu.RLock()
	defer s.mu.RUnlock()
	return s.getConsensusGraphLocked(id)
}

func (s *Storage) getConsensusGraphLocked(id string) (*domain.ConsensusGraph, error) {
	var graphs []*domain.ConsensusGraph
	if err := s.load(collectionGraphs, &graphs); err != nil {
		return nil, err
	}
	var graph *domain.ConsensusGraph
	for _, g := range graphs {
		if g.ID == id {
			graph = &domain.ConsensusGraph{
				ID:          g.ID,
				Name:        g.Name,
				Description: g.Description,
				CreatedAt:   g.CreatedAt,
				UpdatedAt:   g.UpdatedAt,
			}
			break
		}
	}
	if graph == nil {
		return nil, nil
	}

	nodes, err := s.listGraphNodesLocked(id)
	if err != nil {
		return nil, err
	}
	positions, err := s.listGraphNodePositionsLocked(id)
	if err != nil {
		return nil, err
	}
	edges, err := s.listGraphEdgesLocked(id)
	if err != nil {
		return nil, err
	}
	ordered, err := topologicalConsensusOrder(nodes, edges)
	if err != nil {
		return nil, err
	}
	graph.Nodes = ordered
	graph.Edges = edges
	graph.NodePositions = positions
	return graph, nil
}

// AddConsensusGraphNode 将已有共识加入图（幂等）。
func (s *Storage) AddConsensusGraphNode(graphID, consensusID string) (*domain.ConsensusGraph, error) {
	s.mu.Lock()
	defer s.mu.Unlock()

	graph, err := s.getConsensusGraphLocked(graphID)
	if err != nil || graph == nil {
		return graph, err
	}
	consensus, err := s.getConsensusLocked(consensusID)
	if err != nil {
		return nil, err
	}
	if consensus == nil {
		return nil, nil
	}

	var nodes []*graphNode
	if err := s.load(collectionGraphNodes, &nodes); err != nil {
		return nil, err
	}
	for _, n := range nodes {
		if n.GraphID == graphID && n.ConsensusID == consensusID {
			return s.getConsensusGraphLocked(graphID)
		}
	}
	nodes = append(nodes, &graphNode{GraphID: graphID, ConsensusID: consensusID})
	if err := s.save(collectionGraphNodes, nodes); err != nil {
		return nil, err
	}
	if err := s.touchConsensusGraphLocked(graphID); err != nil {
		return nil, err
	}
	return s.getConsensusGraphLocked(graphID)
}

// UpdateConsensusGraphNodePosition 保存图中节点的画布位置。
func (s *Storage) UpdateConsensusGraphNodePosition(
	graphID,
	consensusID string,
	position domain.ConsensusGraphNodePosition,
) (*domain.ConsensusGraph, error) {
	s.mu.Lock()
	defer s.mu.Unlock()

	var nodes []*graphNode
	if err := s.load(collectionGraphNodes, &nodes); err != nil {
		return nil, err
	}
	found := false
	for _, n := range nodes {
		if n.GraphID == graphID && n.ConsensusID == consensusID {
			x, y := position.X, position.Y
			n.X, n.Y = &x, &y
			found = true
			break
		}
	}
	if !found {
		return nil, nil
	}
	if err := s.save(collectionGraphNodes, nodes); err != nil {
		return nil, err
	}
	if err := s.touchConsensusGraphLocked(graphID); err != nil {
		return nil, err
	}
	return s.getConsensusGraphLocked(graphID)
}

// RemoveConsensusGraphNode 从图中移除共识及其相关图边。
func (s *Storage) RemoveConsensusGraphNode(graphID, consensusID string) (*domain.ConsensusGraph, error) {
	s.mu.Lock()
	defer s.mu.Unlock()

	graph, err := s.getConsensusGraphLocked(graphID)
	if err != nil || graph == nil {
		return graph, err
	}

	var relations []*domain.ConsensusRelation
	if err := s.load(collectionConsensusRelations, &relations); err != nil {
		return nil, err
	}
	dropRelation := make(map[string]struct{})
	for _, r := range relations {
		if r.From == consensusID || r.To == consensusID {
			dropRelation[r.ID] = struct{}{}
		}
	}

	var edges []*graphEdge
	if err := s.load(collectionGraphEdges, &edges); err != nil {
		return nil, err
	}
	keptEdges := make([]*graphEdge, 0, len(edges))
	for _, e := range edges {
		if e.GraphID != graphID {
			keptEdges = append(keptEdges, e)
			continue
		}
		if _, drop := dropRelation[e.RelationID]; drop {
			continue
		}
		keptEdges = append(keptEdges, e)
	}
	if err := s.save(collectionGraphEdges, keptEdges); err != nil {
		return nil, err
	}

	var nodes []*graphNode
	if err := s.load(collectionGraphNodes, &nodes); err != nil {
		return nil, err
	}
	keptNodes := make([]*graphNode, 0, len(nodes))
	for _, n := range nodes {
		if n.GraphID == graphID && n.ConsensusID == consensusID {
			continue
		}
		keptNodes = append(keptNodes, n)
	}
	if err := s.save(collectionGraphNodes, keptNodes); err != nil {
		return nil, err
	}
	if err := s.touchConsensusGraphLocked(graphID); err != nil {
		return nil, err
	}
	return s.getConsensusGraphLocked(graphID)
}

// AddConsensusGraphEdge 将已有关系加入图，拒绝自环与成环。
func (s *Storage) AddConsensusGraphEdge(graphID, relationID string) (*domain.ConsensusGraph, error) {
	s.mu.Lock()
	defer s.mu.Unlock()

	graph, err := s.getConsensusGraphLocked(graphID)
	if err != nil || graph == nil {
		return graph, err
	}
	relation, err := s.getConsensusRelationLocked(relationID)
	if err != nil {
		return nil, err
	}
	if relation == nil || relation.From == relation.To {
		return nil, ErrConsensusGraphEdge
	}
	if err := validateEdgeInGraph(graph, relation); err != nil {
		return nil, err
	}
	for _, edge := range graph.Edges {
		if edge.ID == relationID {
			return graph, nil
		}
	}
	edges := append(append([]*domain.ConsensusRelation{}, graph.Edges...), relation)
	if _, err := topologicalConsensusOrder(graph.Nodes, edges); err != nil {
		return nil, ErrConsensusGraphCycle
	}

	var stored []*graphEdge
	if err := s.load(collectionGraphEdges, &stored); err != nil {
		return nil, err
	}
	stored = append(stored, &graphEdge{GraphID: graphID, RelationID: relationID})
	if err := s.save(collectionGraphEdges, stored); err != nil {
		return nil, err
	}
	if err := s.touchConsensusGraphLocked(graphID); err != nil {
		return nil, err
	}
	return s.getConsensusGraphLocked(graphID)
}

// AddConsensusGraphRelation 建关系并加入图（两步一起做完）。
func (s *Storage) AddConsensusGraphRelation(graphID string, relation *domain.ConsensusRelation) (*domain.ConsensusGraph, error) {
	s.mu.Lock()
	defer s.mu.Unlock()

	graph, err := s.getConsensusGraphLocked(graphID)
	if err != nil || graph == nil {
		return graph, err
	}
	if relation.From == relation.To || relation.RelationType == "" {
		return nil, ErrConsensusGraphEdge
	}
	if err := validateEdgeInGraph(graph, relation); err != nil {
		return nil, err
	}
	edges := append(append([]*domain.ConsensusRelation{}, graph.Edges...), relation)
	if _, err := topologicalConsensusOrder(graph.Nodes, edges); err != nil {
		return nil, ErrConsensusGraphCycle
	}

	var relations []*domain.ConsensusRelation
	if err := s.load(collectionConsensusRelations, &relations); err != nil {
		return nil, err
	}
	relations = append(relations, relation)
	if err := s.save(collectionConsensusRelations, relations); err != nil {
		return nil, err
	}

	var stored []*graphEdge
	if err := s.load(collectionGraphEdges, &stored); err != nil {
		return nil, err
	}
	stored = append(stored, &graphEdge{GraphID: graphID, RelationID: relation.ID})
	if err := s.save(collectionGraphEdges, stored); err != nil {
		return nil, err
	}
	if err := s.touchConsensusGraphLocked(graphID); err != nil {
		return nil, err
	}
	return s.getConsensusGraphLocked(graphID)
}

// RemoveConsensusGraphEdge 从图中移除边，保留全局关系。
func (s *Storage) RemoveConsensusGraphEdge(graphID, relationID string) (*domain.ConsensusGraph, error) {
	s.mu.Lock()
	defer s.mu.Unlock()

	graph, err := s.getConsensusGraphLocked(graphID)
	if err != nil || graph == nil {
		return graph, err
	}

	var edges []*graphEdge
	if err := s.load(collectionGraphEdges, &edges); err != nil {
		return nil, err
	}
	kept := make([]*graphEdge, 0, len(edges))
	for _, e := range edges {
		if e.GraphID == graphID && e.RelationID == relationID {
			continue
		}
		kept = append(kept, e)
	}
	if err := s.save(collectionGraphEdges, kept); err != nil {
		return nil, err
	}
	if err := s.touchConsensusGraphLocked(graphID); err != nil {
		return nil, err
	}
	return s.getConsensusGraphLocked(graphID)
}

// ---------- 备忘 ----------

// AddMemo 添加备忘：来源消息必须存在，且不得已被其它备忘占用。
func (s *Storage) AddMemo(memo *domain.Memo) error {
	s.mu.Lock()
	defer s.mu.Unlock()

	var memos []*domain.Memo
	if err := s.load(collectionMemos, &memos); err != nil {
		return err
	}
	for _, existing := range memos {
		if existing.ID == memo.ID {
			return fmt.Errorf("storage: memos/%s: already exists", memo.ID)
		}
	}
	if err := s.assertMessageIDsFreeLocked(memos, memo.SourceMessageIDs, ""); err != nil {
		return err
	}
	memos = append(memos, memo)
	return s.save(collectionMemos, memos)
}

// GetMemo 获取备忘，不存在返回 nil。
func (s *Storage) GetMemo(id string) (*domain.Memo, error) {
	s.mu.RLock()
	defer s.mu.RUnlock()
	return s.getMemoLocked(id)
}

func (s *Storage) getMemoLocked(id string) (*domain.Memo, error) {
	var memos []*domain.Memo
	if err := s.load(collectionMemos, &memos); err != nil {
		return nil, err
	}
	for _, memo := range memos {
		if memo.ID == id {
			return memo, nil
		}
	}
	return nil, nil
}

// ListMemos 列出备忘，可按状态过滤（按创建时间）。
func (s *Storage) ListMemos(status *string) ([]*domain.Memo, error) {
	s.mu.RLock()
	defer s.mu.RUnlock()

	var memos []*domain.Memo
	if err := s.load(collectionMemos, &memos); err != nil {
		return nil, err
	}
	out := make([]*domain.Memo, 0, len(memos))
	for _, memo := range memos {
		if status != nil && memo.Status != *status {
			continue
		}
		out = append(out, memo)
	}
	sort.SliceStable(out, func(i, j int) bool {
		if out[i].CreatedAt.Equal(out[j].CreatedAt) {
			return out[i].ID < out[j].ID
		}
		return out[i].CreatedAt.Before(out[j].CreatedAt)
	})
	return out, nil
}

// UpdateMemo 修改备忘的标题与正文；只有 open 状态可改。
func (s *Storage) UpdateMemo(id, title, body string) (*domain.Memo, error) {
	s.mu.Lock()
	defer s.mu.Unlock()

	var memos []*domain.Memo
	if err := s.load(collectionMemos, &memos); err != nil {
		return nil, err
	}
	for _, memo := range memos {
		if memo.ID != id {
			continue
		}
		if memo.Status != domain.MemoStatusOpen {
			return nil, ErrMemoState
		}
		memo.Title = title
		memo.Body = body
		memo.UpdatedAt = time.Now().UTC()
		if err := s.save(collectionMemos, memos); err != nil {
			return nil, err
		}
		return memo, nil
	}
	return nil, nil
}

// AppendMemoMessages 追加来源消息：只增不删，同一条消息不得跨备忘重复归属。
func (s *Storage) AppendMemoMessages(id string, messageIDs []string) (*domain.Memo, error) {
	s.mu.Lock()
	defer s.mu.Unlock()

	var memos []*domain.Memo
	if err := s.load(collectionMemos, &memos); err != nil {
		return nil, err
	}
	var memo *domain.Memo
	for _, existing := range memos {
		if existing.ID == id {
			memo = existing
			break
		}
	}
	if memo == nil {
		return nil, nil
	}
	if memo.Status != domain.MemoStatusOpen {
		return nil, ErrMemoState
	}

	ids := uniqueIDs(messageIDs)
	if err := s.assertMessageIDsFreeLocked(memos, ids, memo.ID); err != nil {
		return nil, err
	}
	added := false
	for _, messageID := range ids {
		if containsID(memo.SourceMessageIDs, messageID) {
			continue
		}
		memo.SourceMessageIDs = append(memo.SourceMessageIDs, messageID)
		added = true
	}
	if !added {
		return memo, nil
	}
	memo.UpdatedAt = time.Now().UTC()
	if err := s.save(collectionMemos, memos); err != nil {
		return nil, err
	}
	return memo, nil
}

// SettleMemo 收口：原子创建一条已确认共识并绑定到备忘，同时冻结拍板人、参与人与时间。
func (s *Storage) SettleMemo(
	id string,
	consensus *domain.Consensus,
	participants []string,
	settledBy,
	body string,
) (*domain.Memo, error) {
	s.mu.Lock()
	defer s.mu.Unlock()

	var memos []*domain.Memo
	if err := s.load(collectionMemos, &memos); err != nil {
		return nil, err
	}
	var memo *domain.Memo
	for _, existing := range memos {
		if existing.ID == id {
			memo = existing
			break
		}
	}
	if memo == nil {
		return nil, nil
	}
	if memo.Status != domain.MemoStatusOpen {
		return nil, ErrMemoState
	}

	var consensuses []*domain.Consensus
	if err := s.load(collectionConsensuses, &consensuses); err != nil {
		return nil, err
	}
	for _, existing := range consensuses {
		if existing.ID == consensus.ID {
			return nil, fmt.Errorf("storage: consensuses/%s: already exists", consensus.ID)
		}
	}
	consensuses = append(consensuses, consensus)
	// 先落共识：备忘一旦绑定 consensus_id，被指向的共识必须已经存在。
	if err := s.save(collectionConsensuses, consensuses); err != nil {
		return nil, err
	}

	now := time.Now().UTC()
	consensusID := consensus.ID
	settledByValue := settledBy
	memo.Status = domain.MemoStatusSettled
	memo.ConsensusID = &consensusID
	memo.Body = body
	if participants != nil {
		memo.Participants = participants
	}
	if memo.Participants == nil {
		memo.Participants = []string{}
	}
	memo.SettledAt = &now
	memo.SettledBy = &settledByValue
	memo.UpdatedAt = now
	if err := s.save(collectionMemos, memos); err != nil {
		return nil, err
	}
	return memo, nil
}

// ArchiveMemo 归档：只有 settled 状态可归档，归档后全部字段只读。
func (s *Storage) ArchiveMemo(id string) (*domain.Memo, error) {
	s.mu.Lock()
	defer s.mu.Unlock()

	var memos []*domain.Memo
	if err := s.load(collectionMemos, &memos); err != nil {
		return nil, err
	}
	for _, memo := range memos {
		if memo.ID != id {
			continue
		}
		if memo.Status != domain.MemoStatusSettled {
			return nil, ErrMemoState
		}
		memo.Status = domain.MemoStatusArchived
		memo.UpdatedAt = time.Now().UTC()
		if err := s.save(collectionMemos, memos); err != nil {
			return nil, err
		}
		return memo, nil
	}
	return nil, nil
}

// assertMessageIDsFreeLocked 校验消息存在，且未被 selfID 以外的备忘占用。
func (s *Storage) assertMessageIDsFreeLocked(memos []*domain.Memo, messageIDs []string, selfID string) error {
	ids := uniqueIDs(messageIDs)
	if len(ids) == 0 {
		return nil
	}

	var messages []*domain.Message
	if err := s.load(collectionMessages, &messages); err != nil {
		return err
	}
	known := make(map[string]struct{}, len(messages))
	for _, message := range messages {
		known[message.ID] = struct{}{}
	}
	for _, id := range ids {
		if _, ok := known[id]; !ok {
			return fmt.Errorf("storage: messages/%s: %w", id, ErrMessageNotFound)
		}
	}

	for _, memo := range memos {
		if memo.ID == selfID {
			continue
		}
		for _, id := range ids {
			if containsID(memo.SourceMessageIDs, id) {
				return fmt.Errorf("storage: memos/%s: message %s: %w", memo.ID, id, ErrMessageOwned)
			}
		}
	}
	return nil
}

// uniqueIDs 去重并丢掉空串。
func uniqueIDs(ids []string) []string {
	seen := make(map[string]struct{}, len(ids))
	out := make([]string, 0, len(ids))
	for _, id := range ids {
		if id == "" {
			continue
		}
		if _, ok := seen[id]; ok {
			continue
		}
		seen[id] = struct{}{}
		out = append(out, id)
	}
	return out
}

// containsID 判断 ID 是否已在集合中。
func containsID(ids []string, id string) bool {
	for _, existing := range ids {
		if existing == id {
			return true
		}
	}
	return false
}

// ---------- 内部辅助 ----------

func validateEdgeInGraph(graph *domain.ConsensusGraph, relation *domain.ConsensusRelation) error {
	nodeIDs := make(map[string]struct{}, len(graph.Nodes))
	for _, node := range graph.Nodes {
		nodeIDs[node.ID] = struct{}{}
	}
	if _, ok := nodeIDs[relation.From]; !ok {
		return ErrConsensusGraphEdge
	}
	if _, ok := nodeIDs[relation.To]; !ok {
		return ErrConsensusGraphEdge
	}
	return nil
}

func (s *Storage) listGraphNodesLocked(graphID string) ([]*domain.Consensus, error) {
	var nodes []*graphNode
	if err := s.load(collectionGraphNodes, &nodes); err != nil {
		return nil, err
	}
	var consensuses []*domain.Consensus
	if err := s.load(collectionConsensuses, &consensuses); err != nil {
		return nil, err
	}
	byID := make(map[string]*domain.Consensus, len(consensuses))
	for _, c := range consensuses {
		byID[c.ID] = c
	}
	out := make([]*domain.Consensus, 0, len(nodes))
	for _, n := range nodes {
		if n.GraphID != graphID {
			continue
		}
		if c, ok := byID[n.ConsensusID]; ok {
			out = append(out, c)
		}
	}
	sort.SliceStable(out, func(i, j int) bool {
		if out[i].CreatedAt.Equal(out[j].CreatedAt) {
			return out[i].ID < out[j].ID
		}
		return out[i].CreatedAt.Before(out[j].CreatedAt)
	})
	return out, nil
}

func (s *Storage) listGraphNodePositionsLocked(graphID string) (map[string]domain.ConsensusGraphNodePosition, error) {
	var nodes []*graphNode
	if err := s.load(collectionGraphNodes, &nodes); err != nil {
		return nil, err
	}
	positions := make(map[string]domain.ConsensusGraphNodePosition)
	for _, n := range nodes {
		if n.GraphID != graphID || n.X == nil || n.Y == nil {
			continue
		}
		positions[n.ConsensusID] = domain.ConsensusGraphNodePosition{X: *n.X, Y: *n.Y}
	}
	return positions, nil
}

func (s *Storage) listGraphEdgesLocked(graphID string) ([]*domain.ConsensusRelation, error) {
	var edges []*graphEdge
	if err := s.load(collectionGraphEdges, &edges); err != nil {
		return nil, err
	}
	var relations []*domain.ConsensusRelation
	if err := s.load(collectionConsensusRelations, &relations); err != nil {
		return nil, err
	}
	byID := make(map[string]*domain.ConsensusRelation, len(relations))
	for _, r := range relations {
		byID[r.ID] = r
	}
	out := make([]*domain.ConsensusRelation, 0, len(edges))
	for _, e := range edges {
		if e.GraphID != graphID {
			continue
		}
		if r, ok := byID[e.RelationID]; ok {
			out = append(out, r)
		}
	}
	sort.SliceStable(out, func(i, j int) bool { return out[i].ID < out[j].ID })
	return out, nil
}

func (s *Storage) touchConsensusGraphLocked(graphID string) error {
	var graphs []*domain.ConsensusGraph
	if err := s.load(collectionGraphs, &graphs); err != nil {
		return err
	}
	for _, g := range graphs {
		if g.ID == graphID {
			g.UpdatedAt = time.Now().UTC()
			return s.save(collectionGraphs, graphs)
		}
	}
	return nil
}

// topologicalConsensusOrder 按 DAG 拓扑排序节点；有环返回 ErrConsensusGraphCycle。
func topologicalConsensusOrder(nodes []*domain.Consensus, edges []*domain.ConsensusRelation) ([]*domain.Consensus, error) {
	nodeByID := make(map[string]*domain.Consensus, len(nodes))
	indegree := make(map[string]int, len(nodes))
	adjacency := make(map[string][]string, len(nodes))
	for _, node := range nodes {
		nodeByID[node.ID] = node
		indegree[node.ID] = 0
	}
	for _, edge := range edges {
		if _, fromExists := nodeByID[edge.From]; !fromExists {
			return nil, ErrConsensusGraphEdge
		}
		if _, toExists := nodeByID[edge.To]; !toExists {
			return nil, ErrConsensusGraphEdge
		}
		adjacency[edge.From] = append(adjacency[edge.From], edge.To)
		indegree[edge.To]++
	}

	ordered := make([]*domain.Consensus, 0, len(nodes))
	remaining := append([]*domain.Consensus{}, nodes...)
	for len(remaining) > 0 {
		next := -1
		for index, node := range remaining {
			if indegree[node.ID] == 0 {
				next = index
				break
			}
		}
		if next == -1 {
			return nil, ErrConsensusGraphCycle
		}
		node := remaining[next]
		remaining = append(remaining[:next], remaining[next+1:]...)
		ordered = append(ordered, node)
		for _, target := range adjacency[node.ID] {
			indegree[target]--
		}
	}
	return ordered, nil
}
