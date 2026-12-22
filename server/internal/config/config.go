package config

import (
	"os"
	"path/filepath"
	"strconv"
	"strings"
)

type SMTPConfig struct {
	Provider string `json:"provider"` // qq | 163 | 126 | gmail | resend | custom
	Host     string `json:"host"`
	Port     int    `json:"port"`
	User     string `json:"user"`
	Pass     string `json:"pass"`
	From     string `json:"from"`
	TLS      string `json:"tls"` // ssl | starttls | none
}

type SMTPPreset struct {
	ID   string `json:"id"`
	Name string `json:"name"`
	Host string `json:"host"`
	Port int    `json:"port"`
	TLS  string `json:"tls"`
	Hint string `json:"hint"`
}

var SMTPPresets = []SMTPPreset{
	{ID: "qq", Name: "QQ 邮箱", Host: "smtp.qq.com", Port: 465, TLS: "ssl", Hint: "使用 16 位 SMTP 授权码（设置→账号→POP3/SMTP）"},
	{ID: "163", Name: "网易 163 邮箱", Host: "smtp.163.com", Port: 465, TLS: "ssl", Hint: "使用网易客户端授权密码"},
	{ID: "126", Name: "网易 126 邮箱", Host: "smtp.126.com", Port: 465, TLS: "ssl", Hint: "使用网易客户端授权密码"},
	{ID: "gmail", Name: "Gmail", Host: "smtp.gmail.com", Port: 587, TLS: "starttls", Hint: "使用 Google 应用专用密码（需海外网络）"},
	{ID: "resend", Name: "Resend SMTP", Host: "smtp.resend.com", Port: 465, TLS: "ssl", Hint: "用户名固定为 resend，密码填 API Key"},
	{ID: "custom", Name: "自定义 SMTP", Host: "", Port: 465, TLS: "ssl", Hint: "手动填写 SMTP 主机与端口"},
}

func ResolveSMTPPreset(c SMTPConfig) SMTPConfig {
	p := strings.ToLower(strings.TrimSpace(c.Provider))
	c.Provider = p
	for _, preset := range SMTPPresets {
		if preset.ID == p && preset.ID != "custom" {
			if strings.TrimSpace(c.Host) == "" {
				c.Host = preset.Host
			}
			if c.Port <= 0 {
				c.Port = preset.Port
			}
			if strings.TrimSpace(c.TLS) == "" {
				c.TLS = preset.TLS
			}
			break
		}
	}
	if c.Port <= 0 {
		c.Port = 465
	}
	if strings.TrimSpace(c.TLS) == "" {
		c.TLS = "ssl"
	}
	if strings.TrimSpace(c.From) == "" {
		c.From = c.User
	}
	return c
}

type Config struct {
	ListenAddr       string
	DataDir          string
	AvatarDir        string
	DBPath           string
	MasterKey        string
	JWTSecret        string
	BackupPassphrase string
	AdminEmail       string
	AdminPassword    string
	CORSOrigin       string
	RegEnabled       bool
	RegIPDailyLimit  int
	TurnstileSecret  string
	SMTPPrimary      SMTPConfig
	SMTPFallback     SMTPConfig
}

func envOr(key, fallback string) string {
	if v := strings.TrimSpace(os.Getenv(key)); v != "" {
		return v
	}
	return fallback
}

func envIntOr(key string, fallback int) int {
	if v := strings.TrimSpace(os.Getenv(key)); v != "" {
		if n, err := strconv.Atoi(v); err == nil {
			return n
		}
	}
	return fallback
}

func envBoolOr(key string, fallback bool) bool {
	if v := strings.ToLower(strings.TrimSpace(os.Getenv(key))); v != "" {
		return v == "1" || v == "true" || v == "yes" || v == "on"
	}
	return fallback
}

func Load() Config {
	dataDir := envOr("GM_DATA_DIR", "./globalmeow-data")
	return Config{
		ListenAddr:       envOr("GM_LISTEN_ADDR", ":8080"),
		DataDir:          dataDir,
		AvatarDir:        filepath.Join(dataDir, "avatars"),
		DBPath:           filepath.Join(dataDir, "globalmeow-server.db"),
		MasterKey:        envOr("GM_MASTER_KEY", "change-me-to-a-strong-32-byte-secret-key"),
		JWTSecret:        envOr("GM_JWT_SECRET", "change-me-to-another-strong-secret-key"),
		BackupPassphrase: strings.TrimSpace(os.Getenv("GM_BACKUP_PASSPHRASE")),
		AdminEmail:       strings.ToLower(envOr("GM_ADMIN_EMAIL", "admin@globalmeow.local")),
		AdminPassword:    envOr("GM_ADMIN_PASSWORD", "admin123456"),
		CORSOrigin:       envOr("GM_CORS_ORIGIN", "*"),
		RegEnabled:       envBoolOr("GM_REG_ENABLED", true),
		RegIPDailyLimit:  envIntOr("GM_REG_IP_DAILY_LIMIT", 3),
		TurnstileSecret:  strings.TrimSpace(os.Getenv("GM_TURNSTILE_SECRET")),
		SMTPPrimary: ResolveSMTPPreset(SMTPConfig{
			Provider: envOr("GM_SMTP_PROVIDER", "qq"),
			Host:     os.Getenv("GM_SMTP_HOST"),
			Port:     envIntOr("GM_SMTP_PORT", 0),
			User:     strings.TrimSpace(os.Getenv("GM_SMTP_USER")),
			Pass:     strings.TrimSpace(os.Getenv("GM_SMTP_PASS")),
			From:     strings.TrimSpace(os.Getenv("GM_SMTP_FROM")),
			TLS:      os.Getenv("GM_SMTP_TLS"),
		}),
		SMTPFallback: ResolveSMTPPreset(SMTPConfig{
			Provider: envOr("GM_SMTP_FALLBACK_PROVIDER", ""),
			Host:     os.Getenv("GM_SMTP_FALLBACK_HOST"),
			Port:     envIntOr("GM_SMTP_FALLBACK_PORT", 0),
			User:     strings.TrimSpace(os.Getenv("GM_SMTP_FALLBACK_USER")),
			Pass:     strings.TrimSpace(os.Getenv("GM_SMTP_FALLBACK_PASS")),
			From:     strings.TrimSpace(os.Getenv("GM_SMTP_FALLBACK_FROM")),
			TLS:      os.Getenv("GM_SMTP_FALLBACK_TLS"),
		}),
	}
}
