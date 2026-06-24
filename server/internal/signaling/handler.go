package signaling

import (
	"encoding/json"
	"log"
	"net"
	"net/http"
	"regexp"
	"sync"
	"time"

	"github.com/gorilla/websocket"
	"github.com/phone-app/server/internal/hub"
	"github.com/phone-app/server/internal/protocol"
)

var usernameRe = regexp.MustCompile(`^[a-zA-Z0-9_]{3,32}$`)

var upgrader = websocket.Upgrader{
	ReadBufferSize:  1024,
	WriteBufferSize: 1024,
	CheckOrigin: func(r *http.Request) bool {
		return true // local dev; use strict origin check in production
	},
}

type rateLimiter struct {
	mu       sync.Mutex
	buckets  map[string]*tokenBucket
	rate     float64
	capacity float64
}

type tokenBucket struct {
	tokens float64
	last   time.Time
}

func newRateLimiter(rate, capacity float64) *rateLimiter {
	return &rateLimiter{
		buckets:  make(map[string]*tokenBucket),
		rate:     rate,
		capacity: capacity,
	}
}

func (rl *rateLimiter) allow(key string) bool {
	rl.mu.Lock()
	defer rl.mu.Unlock()
	now := time.Now()
	b, ok := rl.buckets[key]
	if !ok {
		b = &tokenBucket{tokens: rl.capacity, last: now}
		rl.buckets[key] = b
	}
	elapsed := now.Sub(b.last).Seconds()
	b.tokens += elapsed * rl.rate
	if b.tokens > rl.capacity {
		b.tokens = rl.capacity
	}
	b.last = now
	if b.tokens < 1 {
		return false
	}
	b.tokens--
	return true
}

type Handler struct {
	hub   *hub.Hub
	limit *rateLimiter
}

func NewHandler(h *hub.Hub) *Handler {
	return &Handler{
		hub:   h,
		limit: newRateLimiter(5, 10),
	}
}

func clientIP(r *http.Request) string {
	if xff := r.Header.Get("X-Forwarded-For"); xff != "" {
		return xff
	}
	host, _, err := net.SplitHostPort(r.RemoteAddr)
	if err != nil {
		return r.RemoteAddr
	}
	return host
}

func (h *Handler) Health(w http.ResponseWriter, _ *http.Request) {
	w.Header().Set("Content-Type", "application/json")
	_, _ = w.Write([]byte(`{"status":"ok"}`))
}

func (h *Handler) WebSocket(w http.ResponseWriter, r *http.Request) {
	ip := clientIP(r)
	if !h.limit.allow(ip) {
		http.Error(w, "rate limited", http.StatusTooManyRequests)
		return
	}

	conn, err := upgrader.Upgrade(w, r, nil)
	if err != nil {
		log.Printf("upgrade error: %v", err)
		return
	}

	// Wait for register message before adding to hub
	conn.SetReadLimit(64 * 1024)
	_ = conn.SetReadDeadline(time.Now().Add(30 * time.Second))
	_, message, err := conn.ReadMessage()
	if err != nil {
		_ = conn.Close()
		return
	}

	var env protocol.Envelope
	if err := json.Unmarshal(message, &env); err != nil || env.Type != protocol.TypeRegister {
		_ = conn.WriteMessage(websocket.TextMessage, mustJSON(protocol.NewEnvelope(protocol.TypeError, "", "", protocol.ErrorPayload{
			Code:    "register_required",
			Message: "first message must be register",
		})))
		_ = conn.Close()
		return
	}

	var reg protocol.RegisterPayload
	if err := json.Unmarshal(env.Payload, &reg); err != nil {
		_ = conn.Close()
		return
	}

	if !usernameRe.MatchString(reg.Username) {
		_ = conn.WriteMessage(websocket.TextMessage, mustJSON(protocol.NewEnvelope(protocol.TypeError, "", "", protocol.ErrorPayload{
			Code:    "invalid_username",
			Message: "username must be 3-32 alphanumeric/underscore",
		})))
		_ = conn.Close()
		return
	}

	if reg.IdentityKey == "" {
		_ = conn.WriteMessage(websocket.TextMessage, mustJSON(protocol.NewEnvelope(protocol.TypeError, "", "", protocol.ErrorPayload{
			Code:    "missing_identity_key",
			Message: "identity_key required",
		})))
		_ = conn.Close()
		return
	}

	client := &hub.Client{
		Username:    reg.Username,
		IdentityKey: reg.IdentityKey,
		Conn:        conn,
		Send:        make(chan []byte, 256),
		Hub:         h.hub,
	}

	if err := h.hub.Register(client); err != nil {
		if he, ok := err.(*hub.HubError); ok {
			_ = conn.WriteMessage(websocket.TextMessage, mustJSON(protocol.NewEnvelope(protocol.TypeError, "", "", protocol.ErrorPayload{
				Code:    he.Code,
				Message: he.Message,
			})))
		}
		_ = conn.Close()
		return
	}

	_ = conn.WriteMessage(websocket.TextMessage, mustJSON(protocol.NewEnvelope(protocol.TypeRegistered, "", reg.Username, protocol.RegisteredPayload{
		Username: reg.Username,
	})))

	go client.WritePump()
	client.ReadPump()
}

func mustJSON(v any) []byte {
	b, _ := json.Marshal(v)
	return b
}
