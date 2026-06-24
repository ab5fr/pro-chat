package protocol

import "encoding/json"

const (
	TypeRegister     = "register"
	TypeRegistered   = "registered"
	TypeLookup       = "lookup"
	TypeLookupResult = "lookup_result"
	TypeSignal       = "signal"
	TypePreKeyBundle = "prekey_bundle"
	TypeGroupInvite  = "group_invite"
	TypeError        = "error"
	TypeAck          = "ack"
)

type Envelope struct {
	Type    string          `json:"type"`
	From    string          `json:"from,omitempty"`
	To      string          `json:"to,omitempty"`
	Payload json.RawMessage `json:"payload,omitempty"`
}

type RegisterPayload struct {
	Username    string `json:"username"`
	IdentityKey string `json:"identity_key"` // base64
}

type RegisteredPayload struct {
	Username string `json:"username"`
}

type LookupPayload struct {
	Username string `json:"username"`
}

type LookupResultPayload struct {
	Username    string `json:"username"`
	Online      bool   `json:"online"`
	IdentityKey string `json:"identity_key,omitempty"` // base64, when online
}

type SignalPayload struct {
	Kind    string `json:"kind"` // offer, answer, ice
	SDP     string `json:"sdp,omitempty"`
	Candidate string `json:"candidate,omitempty"`
	SDPMid  string `json:"sdp_mid,omitempty"`
	SDPMLineIndex *int `json:"sdp_mline_index,omitempty"`
	GroupID string `json:"group_id,omitempty"`
}

type PreKeyBundlePayload struct {
	Bundle string `json:"bundle"` // base64 serialized bundle
}

type GroupInvitePayload struct {
	GroupID   string   `json:"group_id"`
	GroupName string   `json:"group_name"`
	Members   []string `json:"members"`
	Creator   string   `json:"creator"`
}

type ErrorPayload struct {
	Code    string `json:"code"`
	Message string `json:"message"`
}

func MustMarshal(v any) json.RawMessage {
	b, err := json.Marshal(v)
	if err != nil {
		panic(err)
	}
	return b
}

func NewEnvelope(msgType, from, to string, payload any) Envelope {
	return Envelope{
		Type:    msgType,
		From:    from,
		To:      to,
		Payload: MustMarshal(payload),
	}
}
