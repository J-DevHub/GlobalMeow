package media

import (
	"bytes"
	"errors"
	"fmt"
	"image"
	"image/jpeg"
	_ "image/png"
	"os"
	"path/filepath"
	"strings"
	"time"

	"github.com/google/uuid"
	"golang.org/x/image/draw"
	_ "golang.org/x/image/webp"
)

const (
	MaxAvatarBytes = 5 * 1024 * 1024 // 5 MB upload cap
	ThumbnailSize  = 160             // 160x160 compact thumbnail (~5-15 KB)
)

// SaveAvatarThumbnail validates, center-crops, resizes to 160x160 JPEG (stripping EXIF),
// writes atomically, and deletes the user's previous avatar file to save disk space.
func SaveAvatarThumbnail(avatarDir, oldFilename string, raw []byte) (string, error) {
	if len(raw) == 0 {
		return "", errors.New("头像文件为空")
	}
	if len(raw) > MaxAvatarBytes {
		return "", errors.New("头像图片不能超过 5 MB")
	}
	if err := os.MkdirAll(avatarDir, 0o755); err != nil {
		return "", err
	}

	src, format, err := image.Decode(bytes.NewReader(raw))
	if err != nil {
		return "", fmt.Errorf("不支持的图片格式，请上传 JPG / PNG / WebP（%w）", err)
	}
	switch strings.ToLower(format) {
	case "jpeg", "png", "webp":
	default:
		return "", errors.New("仅支持 JPG / PNG / WebP 头像")
	}

	bounds := src.Bounds()
	w, h := bounds.Dx(), bounds.Dy()
	if w <= 0 || h <= 0 {
		return "", errors.New("无效图片尺寸")
	}

	// Center square crop
	side := w
	if h < side {
		side = h
	}
	cropX := bounds.Min.X + (w-side)/2
	cropY := bounds.Min.Y + (h-side)/2
	cropRect := image.Rect(cropX, cropY, cropX+side, cropY+side)

	dst := image.NewRGBA(image.Rect(0, 0, ThumbnailSize, ThumbnailSize))
	draw.BiLinear.Scale(dst, dst.Bounds(), src, cropRect, draw.Over, nil)

	var buf bytes.Buffer
	if err := jpeg.Encode(&buf, dst, &jpeg.Options{Quality: 80}); err != nil {
		return "", err
	}

	filename := fmt.Sprintf("av_%d_%s.jpg", time.Now().Unix(), strings.ReplaceAll(uuid.NewString(), "-", "")[:12])
	targetPath := filepath.Join(avatarDir, filename)
	tmpPath := targetPath + ".tmp"
	if err := os.WriteFile(tmpPath, buf.Bytes(), 0o644); err != nil {
		return "", err
	}
	if err := os.Rename(tmpPath, targetPath); err != nil {
		_ = os.Remove(tmpPath)
		return "", err
	}

	DeleteAvatarFile(avatarDir, oldFilename)
	return filename, nil
}

func DeleteAvatarFile(avatarDir, filename string) {
	clean := filepath.Base(strings.TrimSpace(filename))
	if clean == "" || clean == "." || clean == "/" {
		return
	}
	_ = os.Remove(filepath.Join(avatarDir, clean))
}
