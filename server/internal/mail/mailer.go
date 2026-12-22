package mail

import (
	"crypto/tls"
	"errors"
	"fmt"
	"net"
	"net/smtp"
	"strings"
	"time"

	"globalmeow-server/internal/config"
)

// SendWithFallback attempts sending email via primary SMTP, then falls back to secondary SMTP if configured.
func SendWithFallback(primary, fallback config.SMTPConfig, to, subject, htmlBody string) (string, error) {
	primary = config.ResolveSMTPPreset(primary)
	fallback = config.ResolveSMTPPreset(fallback)

	var firstErr error
	if isConfigured(primary) {
		if err := SendSMTP(primary, to, subject, htmlBody); err == nil {
			return primary.Provider, nil
		} else {
			firstErr = err
		}
	}

	if isConfigured(fallback) {
		if err := SendSMTP(fallback, to, subject, htmlBody); err == nil {
			return fallback.Provider + " (fallback)", nil
		} else if firstErr != nil {
			return "", fmt.Errorf("主通道失败(%v)，备用通道也失败(%v)", firstErr, err)
		} else {
			return "", err
		}
	}

	if firstErr != nil {
		return "", firstErr
	}
	return "", errors.New("未配置任何可用的 SMTP 发信通道，请先在 Admin 后台配置 QQ / 163 / 126 / Gmail / Resend")
}

func isConfigured(c config.SMTPConfig) bool {
	return strings.TrimSpace(c.Host) != "" &&
		strings.TrimSpace(c.User) != "" &&
		strings.TrimSpace(c.Pass) != ""
}

func SendSMTP(cfg config.SMTPConfig, to, subject, htmlBody string) error {
	addr := fmt.Sprintf("%s:%d", cfg.Host, cfg.Port)
	from := cfg.From
	if strings.TrimSpace(from) == "" {
		from = cfg.User
	}

	headers := map[string]string{
		"From":         fmt.Sprintf("歪果喵 GlobalMeow <%s>", from),
		"To":           to,
		"Subject":      subject,
		"MIME-Version": "1.0",
		"Content-Type": "text/html; charset=UTF-8",
	}
	var msg strings.Builder
	for k, v := range headers {
		msg.WriteString(k)
		msg.WriteString(": ")
		msg.WriteString(v)
		msg.WriteString("\r\n")
	}
	msg.WriteString("\r\n")
	msg.WriteString(htmlBody)

	auth := smtp.PlainAuth("", cfg.User, cfg.Pass, cfg.Host)
	dialer := &net.Dialer{Timeout: 10 * time.Second}

	var conn net.Conn
	var err error
	if strings.ToLower(cfg.TLS) == "ssl" || cfg.Port == 465 {
		conn, err = tls.DialWithDialer(dialer, "tcp", addr, &tls.Config{ServerName: cfg.Host})
		if err != nil {
			return err
		}
	} else {
		conn, err = dialer.Dial("tcp", addr)
		if err != nil {
			return err
		}
	}
	defer conn.Close()

	client, err := smtp.NewClient(conn, cfg.Host)
	if err != nil {
		return err
	}
	defer client.Quit()

	if strings.ToLower(cfg.TLS) == "starttls" && cfg.Port != 465 {
		if ok, _ := client.Extension("STARTTLS"); ok {
			if err := client.StartTLS(&tls.Config{ServerName: cfg.Host}); err != nil {
				return err
			}
		}
	}

	if err := client.Auth(auth); err != nil {
		return err
	}
	if err := client.Mail(from); err != nil {
		return err
	}
	if err := client.Rcpt(to); err != nil {
		return err
	}
	w, err := client.Data()
	if err != nil {
		return err
	}
	if _, err := w.Write([]byte(msg.String())); err != nil {
		return err
	}
	return w.Close()
}
