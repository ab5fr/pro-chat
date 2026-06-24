package main

import (
	"log"
	"net/http"
	"os"

	"github.com/phone-app/server/internal/hub"
	"github.com/phone-app/server/internal/signaling"
)

func main() {
	addr := envOr("ADDR", ":8080")
	h := hub.New()
	handler := signaling.NewHandler(h)

	mux := http.NewServeMux()
	mux.HandleFunc("/health", handler.Health)
	mux.HandleFunc("/ws", handler.WebSocket)

	log.Printf("signaling server listening on %s", addr)
	if err := http.ListenAndServe(addr, mux); err != nil {
		log.Fatal(err)
	}
}

func envOr(key, fallback string) string {
	if v := os.Getenv(key); v != "" {
		return v
	}
	return fallback
}
