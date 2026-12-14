package store

import (
	"errors"
	"testing"
	"time"

	"github.com/quanttide/qtcloud-connect/provider/internal/domain"
)

func TestNewCreatesParentDirectory(t *testing.T) {
	s, err := New(Config{Driver: "file", Path: t.TempDir()})
	if err != nil {
		t.Fatalf("New() error = %v", err)
	}
	defer s.Close()

	consensuses, err := s.ListConsensuses(nil)
	if err != nil {
		t.Fatalf("ListConsensuses() error = %v", err)
	}
	if len(consensuses) != 0 {
		t.Fatalf("ListConsensuses() len = %d", len(consensuses))
	}
}

func TestUpdateConsensusReturnsNilForMissingRecord(t *testing.T) {
	s, err := New(Config{Driver: "file", Path: t.TempDir()})
	if err != nil {
		t.Fatalf("New() error = %v", err)
	}
	defer s.Close()

	consensus, err := s.UpdateConsensus("missing", "title", "description")
	if err != nil {
		t.Fatalf("UpdateConsensus() error = %v", err)
	}
	if consensus != nil {
		t.Fatalf("UpdateConsensus() = %#v", consensus)
	}
}

func TestUpdateMessageRejectsContentChanges(t *testing.T) {
	s, err := New(Config{Driver: "file", Path: t.TempDir()})
	if err != nil {
		t.Fatalf("New() error = %v", err)
	}
	defer s.Close()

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
	s, err := New(Config{Driver: "file", Path: t.TempDir()})
	if err != nil {
		t.Fatalf("New() error = %v", err)
	}
	defer s.Close()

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
