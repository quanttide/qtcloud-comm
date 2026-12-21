package storage

import (
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
	"testing"
	"time"

	corestorage "github.com/quanttide/quanttide-core-toolkit/packages/go/pkg/storage"

	"github.com/quanttide/qtcloud-connect/provider/internal/domain"
)

func newFileStorage(t *testing.T) *Storage {
	t.Helper()

	s, err := New(Config{Driver: "file", Path: t.TempDir()})
	if err != nil {
		t.Fatalf("New() error = %v", err)
	}
	t.Cleanup(func() { _ = s.Close() })
	return s
}

func TestNewCreatesParentDirectory(t *testing.T) {
	s := newFileStorage(t)

	consensuses, err := s.ListConsensuses(nil)
	if err != nil {
		t.Fatalf("ListConsensuses() error = %v", err)
	}
	if len(consensuses) != 0 {
		t.Fatalf("ListConsensuses() len = %d", len(consensuses))
	}
}

func TestNewRejectsUnknownDriver(t *testing.T) {
	if _, err := New(Config{Driver: "sqlite"}); err == nil {
		t.Fatal("未知驱动应报错，不静默降级")
	}
}

func TestUpdateConsensusReturnsNilForMissingRecord(t *testing.T) {
	s := newFileStorage(t)

	consensus, err := s.UpdateConsensus("missing", "title", "description")
	if err != nil {
		t.Fatalf("UpdateConsensus() error = %v", err)
	}
	if consensus != nil {
		t.Fatalf("UpdateConsensus() = %#v", consensus)
	}
}

func TestUpdateMessageRejectsContentChanges(t *testing.T) {
	s := newFileStorage(t)

	createdAt := time.Date(2026, time.August, 30, 0, 0, 0, 0, time.UTC)
	message := &domain.Message{
		ID:        "m1",
		Content:   "原始消息",
		Type:      "user",
		CreatedAt: createdAt,
	}
	if err := s.AddMessage(message); err != nil {
		t.Fatalf("AddMessage() error = %v", err)
	}

	updated, err := s.UpdateMessage(message.ID, "修改后的消息")
	if !errors.Is(err, ErrMessageImmutable) {
		t.Fatalf("UpdateMessage() error = %v, want ErrMessageImmutable", err)
	}
	if updated != nil {
		t.Fatalf("UpdateMessage() = %#v, want nil", updated)
	}

	stored, err := s.GetMessage(message.ID)
	if err != nil {
		t.Fatalf("GetMessage() error = %v", err)
	}
	if stored == nil || stored.Content != message.Content {
		t.Fatalf("GetMessage() = %#v, want original content", stored)
	}
}

func TestListConsensusesFiltersByStatus(t *testing.T) {
	s := newFileStorage(t)

	now := time.Date(2026, time.August, 29, 0, 0, 0, 0, time.UTC)
	for _, consensus := range []*domain.Consensus{
		{ID: "c1", Title: "待确认", Status: "proposed", CreatedAt: now, UpdatedAt: now},
		{ID: "c2", Title: "已确认", Status: "confirmed", CreatedAt: now, UpdatedAt: now},
	} {
		if err := s.AddConsensus(consensus); err != nil {
			t.Fatalf("AddConsensus() error = %v", err)
		}
	}

	status := "confirmed"
	consensuses, err := s.ListConsensuses(&status)
	if err != nil {
		t.Fatalf("ListConsensuses() error = %v", err)
	}
	if len(consensuses) != 1 || consensuses[0].ID != "c2" {
		t.Fatalf("ListConsensuses() = %#v", consensuses)
	}
}

// 集合仍按旧快照格式落盘：一个集合一个 {name}.json，内容是 JSON 数组。
func TestStorageKeepsSnapshotLayout(t *testing.T) {
	dir := t.TempDir()
	s, err := New(Config{Driver: "file", Path: dir})
	if err != nil {
		t.Fatalf("New() error = %v", err)
	}
	t.Cleanup(func() { _ = s.Close() })

	now := time.Date(2026, time.August, 29, 0, 0, 0, 0, time.UTC)
	if err := s.AddConsensus(&domain.Consensus{
		ID: "c1", Title: "旧格式", Status: "proposed", CreatedAt: now, UpdatedAt: now,
	}); err != nil {
		t.Fatalf("AddConsensus() error = %v", err)
	}

	raw, err := os.ReadFile(filepath.Join(dir, "consensuses.json"))
	if err != nil {
		t.Fatalf("读 consensuses.json: %v", err)
	}
	var stored []domain.Consensus
	if err := json.Unmarshal(raw, &stored); err != nil {
		t.Fatalf("consensuses.json 不是 JSON 数组: %v", err)
	}
	if len(stored) != 1 || stored[0].ID != "c1" {
		t.Fatalf("快照内容 = %#v", stored)
	}
}

// 写后读得回：换一个 Storage 实例（模拟重启/另一个实例）仍能读到。
func TestStorageWriteThenReadAcrossInstances(t *testing.T) {
	dir := t.TempDir()
	s, err := New(Config{Driver: "file", Path: dir})
	if err != nil {
		t.Fatalf("New() error = %v", err)
	}
	t.Cleanup(func() { _ = s.Close() })

	c := domain.Consensus{ID: "c1", Title: "c1", Status: "proposed", CreatedAt: time.Now(), UpdatedAt: time.Now()}
	if err := s.AddConsensus(&c); err != nil {
		t.Fatalf("AddConsensus: %v", err)
	}

	s2, err := New(Config{Driver: "file", Path: dir})
	if err != nil {
		t.Fatalf("New() error = %v", err)
	}
	t.Cleanup(func() { _ = s2.Close() })

	got, err := s2.GetConsensus("c1")
	if err != nil {
		t.Fatalf("GetConsensus: %v", err)
	}
	if got == nil || got.ID != "c1" {
		t.Fatalf("读回 = %#v", got)
	}
}

// 收口先落共识再绑备忘：换个实例读，共识与备忘都在。
func TestSettleMemoPersistsConfirmedConsensus(t *testing.T) {
	dir := t.TempDir()
	s, err := New(Config{Driver: "file", Path: dir})
	if err != nil {
		t.Fatalf("New() error = %v", err)
	}
	t.Cleanup(func() { _ = s.Close() })

	now := time.Date(2026, time.August, 24, 2, 3, 0, 0, time.UTC)
	if err := s.AddMessage(&domain.Message{
		ID: "msg-1", Content: "支付失败时应能一键重试。", Type: "user", CreatedAt: now,
	}); err != nil {
		t.Fatalf("AddMessage() error = %v", err)
	}
	if err := s.AddMemo(&domain.Memo{
		ID:               "memo-1",
		Title:            "支付超时处理方案",
		Status:           domain.MemoStatusOpen,
		SourceMessageIDs: []string{"msg-1"},
		Participants:     []string{"user-xiaolin"},
		CreatedAt:        now,
		UpdatedAt:        now,
	}); err != nil {
		t.Fatalf("AddMemo() error = %v", err)
	}

	consensus := &domain.Consensus{
		ID: "consensus-1", Title: "采用方案一", Description: "改动小、风险可控。",
		Status: "confirmed", CreatedAt: now, UpdatedAt: now,
	}
	settled, err := s.SettleMemo("memo-1", consensus, nil, "user-xiaolin", "采用方案一。")
	if err != nil {
		t.Fatalf("SettleMemo() error = %v", err)
	}
	if settled == nil || settled.Status != domain.MemoStatusSettled || settled.ConsensusID == nil {
		t.Fatalf("SettleMemo() = %#v", settled)
	}

	s2, err := New(Config{Driver: "file", Path: dir})
	if err != nil {
		t.Fatalf("New() error = %v", err)
	}
	t.Cleanup(func() { _ = s2.Close() })

	storedConsensus, err := s2.GetConsensus("consensus-1")
	if err != nil {
		t.Fatalf("GetConsensus() error = %v", err)
	}
	if storedConsensus == nil || storedConsensus.Status != "confirmed" {
		t.Fatalf("读回共识 = %#v", storedConsensus)
	}

	storedMemo, err := s2.GetMemo("memo-1")
	if err != nil {
		t.Fatalf("GetMemo() error = %v", err)
	}
	if storedMemo == nil || storedMemo.ConsensusID == nil || *storedMemo.ConsensusID != "consensus-1" {
		t.Fatalf("读回备忘 = %#v", storedMemo)
	}
}

// 读失败一律报错，不吞成空集合。
func TestStorageReadErrorFails(t *testing.T) {
	s := &Storage{st: failingStorage{err: errors.New("403 AccessDenied")}}
	if _, err := s.ListConsensuses(nil); err == nil {
		t.Fatal("读失败应报错")
	}
}

// 集合不存在按空起步。
func TestStorageMissingCollectionIsEmpty(t *testing.T) {
	s := newFileStorage(t)

	list, err := s.ListMessages()
	if err != nil {
		t.Fatalf("ListMessages: %v", err)
	}
	if len(list) != 0 {
		t.Fatalf("空集合应为 0 条，实际 %d", len(list))
	}
}

// failingStorage 只给读取注入失败，模拟对象存储失联。
type failingStorage struct {
	err error
}

func (f failingStorage) List(string) ([]byte, error) { return nil, f.err }
func (f failingStorage) Get(string, string) ([]byte, error) {
	return nil, f.err
}
func (f failingStorage) Create(string, []byte) (string, error) { return "", f.err }
func (f failingStorage) Update(string, string, []byte) error   { return f.err }
func (f failingStorage) Put(string, string, []byte) error      { return f.err }
func (f failingStorage) Delete(string, string) error           { return f.err }
func (f failingStorage) GetObject(string) ([]byte, error)      { return nil, f.err }
func (f failingStorage) StatObject(string) (corestorage.Object, error) {
	return corestorage.Object{}, f.err
}
func (f failingStorage) PutObject(string, []byte) error { return f.err }
func (f failingStorage) PutObjectIfMatch(string, []byte, string) (corestorage.Object, error) {
	return corestorage.Object{}, f.err
}
func (f failingStorage) DeleteObject(string) error { return f.err }
func (f failingStorage) DeletePrefix(string) error { return f.err }
func (f failingStorage) ListObjects(string, string) (corestorage.Listing, error) {
	return corestorage.Listing{}, f.err
}
func (f failingStorage) Close() error { return nil }
