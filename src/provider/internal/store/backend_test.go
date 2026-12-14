package store

import (
	"errors"
	"testing"
	"time"

	"github.com/quanttide/qtcloud-connect/provider/internal/domain"
)

func domainConsensus(id, status string) domain.Consensus {
	now := time.Now()
	return domain.Consensus{ID: id, Title: id, Status: status, CreatedAt: now, UpdatedAt: now}
}

// fakeBackend 是 backend 的假实现：内存 map，可注入读失败。
type fakeBackend struct {
	data    map[string][]byte
	loadErr error
}

func newFakeBackend() *fakeBackend { return &fakeBackend{data: map[string][]byte{}} }

func (f *fakeBackend) load(name string) ([]byte, bool, error) {
	if f.loadErr != nil {
		return nil, false, f.loadErr
	}
	v, ok := f.data[name]
	return v, ok, nil
}

func (f *fakeBackend) save(name string, data []byte) error {
	f.data[name] = data
	return nil
}

// 写后读得回：换一个 Storage 实例（模拟重启/另一个实例）仍能读到。
func TestStorageWriteThenReadAcrossInstances(t *testing.T) {
	backend := newFakeBackend()
	s := &Storage{backend: backend}

	c := domainConsensus("c1", "proposed")
	if err := s.AddConsensus(&c); err != nil {
		t.Fatalf("AddConsensus: %v", err)
	}
	if _, ok, _ := backend.load("consensuses"); !ok {
		t.Fatal("应写入 consensuses 集合")
	}

	s2 := &Storage{backend: backend}
	got, err := s2.GetConsensus("c1")
	if err != nil {
		t.Fatalf("GetConsensus: %v", err)
	}
	if got == nil || got.ID != "c1" {
		t.Fatalf("读回 = %#v", got)
	}
}

// 读失败一律报错，不吞成空集合。
func TestStorageReadErrorFails(t *testing.T) {
	s := &Storage{backend: &fakeBackend{loadErr: errors.New("403 AccessDenied")}}
	if _, err := s.ListConsensuses(nil); err == nil {
		t.Fatal("读失败应报错")
	}
}

// 集合不存在按空起步。
func TestStorageMissingCollectionIsEmpty(t *testing.T) {
	s := &Storage{backend: newFakeBackend()}
	list, err := s.ListMessages()
	if err != nil {
		t.Fatalf("ListMessages: %v", err)
	}
	if len(list) != 0 {
		t.Fatalf("空集合应为 0 条，实际 %d", len(list))
	}
}
