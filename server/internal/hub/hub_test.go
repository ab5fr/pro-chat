package hub_test

import (
	"testing"

	"github.com/phone-app/server/internal/hub"
)

func TestRegisterAndLookup(t *testing.T) {
	h := hub.New()
	c := &hub.Client{
		Username:    "alice",
		IdentityKey: "abc123",
		Send:        make(chan []byte, 1),
		Hub:         h,
	}

	if err := h.Register(c); err != nil {
		t.Fatalf("register: %v", err)
	}

	online, key := h.Lookup("alice")
	if !online || key != "abc123" {
		t.Fatalf("lookup failed: online=%v key=%s", online, key)
	}

	h.Unregister("alice")
	online, _ = h.Lookup("alice")
	if online {
		t.Fatal("expected offline after unregister")
	}
}

func TestDuplicateUsername(t *testing.T) {
	h := hub.New()
	c1 := &hub.Client{Username: "bob", Send: make(chan []byte, 1), Hub: h}
	c2 := &hub.Client{Username: "bob", Send: make(chan []byte, 1), Hub: h}

	if err := h.Register(c1); err != nil {
		t.Fatal(err)
	}
	if err := h.Register(c2); err == nil {
		t.Fatal("expected duplicate username error")
	}
}
