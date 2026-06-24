# E2EE Flutter Chat

End-to-end encrypted peer-to-peer chat with a Go signaling server. Messages are encrypted on-device with the [Signal Protocol](https://signal.org/docs/) (`libsignal`) and delivered over WebRTC data channels. The server holds **no database** and stores **no messages** — only ephemeral in-memory presence and signaling relay while clients are connected.

## Architecture

```
Flutter Client                    Go Server (in-memory)
┌─────────────────┐              ┌──────────────────┐
│ libsignal E2EE  │── signaling ─│ register/lookup  │
│ WebRTC P2P      │── SDP/ICE ───│ signal relay     │
│ SQLite (local)  │              │ (no persistence) │
└─────────────────┘              └──────────────────┘
         │                                    │
         └──────── encrypted P2P ────────────┘
```

## Prerequisites

- [Flutter](https://flutter.dev) 3.24+
- [Go](https://go.dev) 1.22+

## Quick start

### 1. Start the signaling server

```bash
cd server
go run ./cmd/server
```

Server listens on `:8080` by default. Override with `ADDR=:9000`.

Health check: `GET http://localhost:8080/health`  
WebSocket: `ws://localhost:8080/ws`

### 2. Create Flutter platform files (first time only)

```bash
cd client
flutter create . --project-name phone_app_client
flutter pub get
```

### 3. Run the client

Use two emulators/devices or one emulator + one desktop build:

```bash
cd client
flutter run
```

**Server URL hints:**
| Platform | URL |
|----------|-----|
| Same machine (desktop) | `ws://localhost:8080/ws` |
| Android emulator | `ws://10.0.2.2:8080/ws` |
| Physical device on LAN | `ws://<your-pc-ip>:8080/ws` |

### 4. Chat flow

1. Register with a username on each device
2. **Contacts** → lookup another user (must be online)
3. Send messages — encrypted P2P over WebRTC
4. **Create group** → add online members → mesh P2P connections
5. **Safety number** → verify contact identity out-of-band

## Project layout

```
phone-app/
├── client/          # Flutter app (libsignal + flutter_webrtc)
├── server/          # Go signaling server
└── README.md
```

## Security model

| Data | Server | Client |
|------|--------|--------|
| Message plaintext | Never seen | SQLite (local) |
| Identity public key | In-memory while online | Secure storage |
| Private keys | Never | Secure storage |
| WebRTC signaling | Relayed, not stored | — |

**Limitations (by design):**
- Messages deliver only when peers are online and connected
- Group chats use full WebRTC mesh (~8–12 members practical max)
- Strict NAT may need an external TURN server (relays encrypted bytes only)
- Lost device = lost keys (no account recovery)

## libsignal license

The `libsignal` package is [AGPL-3.0](https://www.gnu.org/licenses/agpl-3.0.html). If you need a permissive license for a closed-source app, replace `libsignal` with a `cryptography`-based implementation.

## Development

```bash
# Build server
cd server && go build -buildvcs=false ./...

# Analyze client
cd client && flutter analyze
```
