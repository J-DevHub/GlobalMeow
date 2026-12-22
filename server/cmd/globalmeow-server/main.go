package main

import (
	"log"
	"net/http"
	"time"

	"globalmeow-server/internal/api"
	"globalmeow-server/internal/config"
	"globalmeow-server/internal/store"
)

func main() {
	cfg := config.Load()
	st, err := store.Open(cfg)
	if err != nil {
		log.Fatalf("[globalmeow-server] failed to open store: %v", err)
	}
	defer st.Close()

	srv := api.NewServer(cfg, st)
	httpSrv := &http.Server{
		Addr:              cfg.ListenAddr,
		Handler:           srv.Handler(),
		ReadHeaderTimeout: 10 * time.Second,
		ReadTimeout:       60 * time.Second,
		WriteTimeout:      120 * time.Second,
		IdleTimeout:       120 * time.Second,
	}

	log.Printf("[globalmeow-server] listening on %s (dataDir=%s)", cfg.ListenAddr, cfg.DataDir)
	log.Printf("[globalmeow-server] admin panel ready at http://localhost%s/admin", cfg.ListenAddr)
	if err := httpSrv.ListenAndServe(); err != nil && err != http.ErrServerClosed {
		log.Fatalf("[globalmeow-server] server error: %v", err)
	}
}
