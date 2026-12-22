package security

import (
	"encoding/json"
	"net/http"
	"net/url"
	"strings"
	"sync"
	"time"
)

var disposableDomains = map[string]bool{
	"tempmail.com":      true,
	"10minutemail.com":  true,
	"guerrillamail.com": true,
	"mailinator.com":    true,
	"yopmail.com":       true,
	"trashmail.com":     true,
	"sharklasers.com":   true,
	"dispostable.com":   true,
	"maildrop.cc":       true,
	"temp-mail.org":     true,
	"mohmal.com":        true,
	"throwawaymail.com": true,
}

// NormalizeEmail canonicalizes email to prevent `+alias` / Gmail dot-variant mass registration.
func NormalizeEmail(raw string) string {
	email := strings.ToLower(strings.TrimSpace(raw))
	parts := strings.Split(email, "@")
	if len(parts) != 2 {
		return email
	}
	local, domain := parts[0], parts[1]
	if idx := strings.IndexByte(local, '+'); idx >= 0 {
		local = local[:idx]
	}
	if domain == "gmail.com" || domain == "googlemail.com" {
		local = strings.ReplaceAll(local, ".", "")
		domain = "gmail.com"
	}
	return local + "@" + domain
}

func IsDisposableEmail(email string, extraBlocked []string) bool {
	parts := strings.Split(strings.ToLower(strings.TrimSpace(email)), "@")
	if len(parts) != 2 {
		return true
	}
	domain := parts[1]
	if disposableDomains[domain] {
		return true
	}
	for _, b := range extraBlocked {
		clean := strings.ToLower(strings.TrimSpace(b))
		if clean != "" && (domain == clean || strings.HasSuffix(domain, "."+clean)) {
			return true
		}
	}
	return false
}

// RateLimiter provides lightweight in-memory sliding-window rate limiting per key.
type RateLimiter struct {
	mu      sync.Mutex
	entries map[string][]time.Time
}

func NewRateLimiter() *RateLimiter {
	return &RateLimiter{entries: make(map[string][]time.Time)}
}

func (rl *RateLimiter) Allow(key string, limit int, window time.Duration) bool {
	if limit <= 0 {
		return true
	}
	now := time.Now()
	cutoff := now.Add(-window)

	rl.mu.Lock()
	defer rl.mu.Unlock()

	list := rl.entries[key]
	pruned := list[:0]
	for _, ts := range list {
		if ts.After(cutoff) {
			pruned = append(pruned, ts)
		}
	}
	if len(pruned) >= limit {
		rl.entries[key] = pruned
		return false
	}
	rl.entries[key] = append(pruned, now)
	return true
}

func ClientIP(r *http.Request) string {
	if xff := strings.TrimSpace(r.Header.Get("X-Forwarded-For")); xff != "" {
		first := strings.TrimSpace(strings.Split(xff, ",")[0])
		if first != "" {
			return first
		}
	}
	if xri := strings.TrimSpace(r.Header.Get("X-Real-IP")); xri != "" {
		return xri
	}
	host := r.RemoteAddr
	if idx := strings.LastIndex(host, ":"); idx > 0 {
		return host[:idx]
	}
	return host
}

// VerifyTurnstile checks Cloudflare Turnstile token when secret is configured.
func VerifyTurnstile(secret, token, remoteIP string) bool {
	if strings.TrimSpace(secret) == "" {
		return true
	}
	if strings.TrimSpace(token) == "" {
		return false
	}
	form := url.Values{}
	form.Set("secret", secret)
	form.Set("response", token)
	if remoteIP != "" {
		form.Set("remoteip", remoteIP)
	}
	client := &http.Client{Timeout: 8 * time.Second}
	resp, err := client.PostForm("https://challenges.cloudflare.com/turnstile/v0/siteverify", form)
	if err != nil {
		return false
	}
	defer resp.Body.Close()
	var parsed struct {
		Success bool `json:"success"`
	}
	if err := json.NewDecoder(resp.Body).Decode(&parsed); err != nil {
		return false
	}
	return parsed.Success
}
