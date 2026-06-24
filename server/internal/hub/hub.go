package hub

import (
	"encoding/json"
	"log"
	"sync"
	"time"

	"github.com/gorilla/websocket"
	"github.com/phone-app/server/internal/protocol"
)

const (
	writeWait      = 10 * time.Second
	pongWait       = 60 * time.Second
	pingPeriod     = (pongWait * 9) / 10
	maxMessageSize = 64 * 1024
	sendBuffer     = 256
)

type Client struct {
	Username    string
	IdentityKey string
	Conn        *websocket.Conn
	Send        chan []byte
	Hub         *Hub
}

type Hub struct {
	mu    sync.RWMutex
	users map[string]*Client
}

func New() *Hub {
	return &Hub{users: make(map[string]*Client)}
}

func (h *Hub) Register(c *Client) error {
	h.mu.Lock()
	defer h.mu.Unlock()
	if _, exists := h.users[c.Username]; exists {
		return ErrUsernameTaken
	}
	h.users[c.Username] = c
	return nil
}

func (h *Hub) Unregister(username string) {
	h.mu.Lock()
	defer h.mu.Unlock()
	if c, ok := h.users[username]; ok {
		delete(h.users, username)
		close(c.Send)
	}
}

func (h *Hub) Lookup(username string) (online bool, identityKey string) {
	h.mu.RLock()
	defer h.mu.RUnlock()
	if c, ok := h.users[username]; ok {
		return true, c.IdentityKey
	}
	return false, ""
}

func (h *Hub) Relay(from, to string, msg []byte) error {
	h.mu.RLock()
	c, ok := h.users[to]
	h.mu.RUnlock()
	if !ok {
		return ErrPeerOffline
	}
	select {
	case c.Send <- msg:
		return nil
	default:
		return ErrPeerBusy
	}
}

func (h *Hub) OnlineUsernames() []string {
	h.mu.RLock()
	defer h.mu.RUnlock()
	names := make([]string, 0, len(h.users))
	for name := range h.users {
		names = append(names, name)
	}
	return names
}

var (
	ErrUsernameTaken = &HubError{Code: "username_taken", Message: "username is already in use"}
	ErrPeerOffline   = &HubError{Code: "peer_offline", Message: "peer is not online"}
	ErrPeerBusy      = &HubError{Code: "peer_busy", Message: "peer send buffer full"}
)

type HubError struct {
	Code    string
	Message string
}

func (e *HubError) Error() string { return e.Message }

func (c *Client) ReadPump() {
	defer func() {
		c.Hub.Unregister(c.Username)
		_ = c.Conn.Close()
	}()
	c.Conn.SetReadLimit(maxMessageSize)
	_ = c.Conn.SetReadDeadline(time.Now().Add(pongWait))
	c.Conn.SetPongHandler(func(string) error {
		return c.Conn.SetReadDeadline(time.Now().Add(pongWait))
	})
	for {
		_, message, err := c.Conn.ReadMessage()
		if err != nil {
			if websocket.IsUnexpectedCloseError(err, websocket.CloseGoingAway, websocket.CloseAbnormalClosure) {
				log.Printf("websocket read error for %s: %v", c.Username, err)
			}
			break
		}
		c.handleMessage(message)
	}
}

func (c *Client) WritePump() {
	ticker := time.NewTicker(pingPeriod)
	defer func() {
		ticker.Stop()
		_ = c.Conn.Close()
	}()
	for {
		select {
		case message, ok := <-c.Send:
			_ = c.Conn.SetWriteDeadline(time.Now().Add(writeWait))
			if !ok {
				_ = c.Conn.WriteMessage(websocket.CloseMessage, []byte{})
				return
			}
			if err := c.Conn.WriteMessage(websocket.TextMessage, message); err != nil {
				return
			}
		case <-ticker.C:
			_ = c.Conn.SetWriteDeadline(time.Now().Add(writeWait))
			if err := c.Conn.WriteMessage(websocket.PingMessage, nil); err != nil {
				return
			}
		}
	}
}

func (c *Client) send(env protocol.Envelope) {
	b, err := json.Marshal(env)
	if err != nil {
		return
	}
	select {
	case c.Send <- b:
	default:
	}
}

func (c *Client) sendError(code, message string) {
	c.send(protocol.NewEnvelope(protocol.TypeError, "", c.Username, protocol.ErrorPayload{
		Code:    code,
		Message: message,
	}))
}

func (c *Client) handleMessage(raw []byte) {
	var env protocol.Envelope
	if err := json.Unmarshal(raw, &env); err != nil {
		c.sendError("invalid_json", "malformed message")
		return
	}

	switch env.Type {
	case protocol.TypeLookup:
		var p protocol.LookupPayload
		if err := json.Unmarshal(env.Payload, &p); err != nil {
			c.sendError("invalid_payload", "lookup payload invalid")
			return
		}
		online, key := c.Hub.Lookup(p.Username)
		c.send(protocol.NewEnvelope(protocol.TypeLookupResult, "", c.Username, protocol.LookupResultPayload{
			Username:    p.Username,
			Online:      online,
			IdentityKey: key,
		}))
	case protocol.TypeSignal, protocol.TypePreKeyBundle, protocol.TypeGroupInvite:
		if env.To == "" {
			c.sendError("missing_to", "recipient required")
			return
		}
		env.From = c.Username
		b, err := json.Marshal(env)
		if err != nil {
			return
		}
		if err := c.Hub.Relay(c.Username, env.To, b); err != nil {
			if he, ok := err.(*HubError); ok {
				c.sendError(he.Code, he.Message)
			}
		}
	default:
		c.sendError("unknown_type", "unsupported message type")
	}
}
