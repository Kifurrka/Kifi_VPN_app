package vkturnproxy

import (
	"context"
	"fmt"
	"sync"
	"time"
)

var (
	captchaBridgeMu sync.Mutex
	captchaKeyCh    chan string
	captchaURI      string
)

const manualCaptchaTimeout = 5 * 60 // seconds — user may need time in WebView

func registerCaptchaKeyChannel(keyCh chan string) {
	captchaBridgeMu.Lock()
	captchaKeyCh = keyCh
	captchaBridgeMu.Unlock()
}

func unregisterCaptchaKeyChannel() {
	captchaBridgeMu.Lock()
	captchaKeyCh = nil
	captchaURI = ""
	captchaBridgeMu.Unlock()
}

func setCaptchaRedirectURI(uri string) {
	captchaBridgeMu.Lock()
	captchaURI = uri
	captchaBridgeMu.Unlock()
	setBridgeState(StatusCaptcha)
	setBridgePhaseDetail(PhaseVkCaptcha, "Откройте капчу VK в окне приложения")
}

func captchaRedirectURI() string {
	captchaBridgeMu.Lock()
	defer captchaBridgeMu.Unlock()
	return captchaURI
}

// SubmitCaptchaToken unblocks manual captcha waiters (Flutter WebView).
func SubmitCaptchaToken(token string) bool {
	if token == "" {
		return false
	}
	captchaBridgeMu.Lock()
	ch := captchaKeyCh
	captchaBridgeMu.Unlock()
	if ch == nil {
		return false
	}
	select {
	case ch <- token:
	case <-time.After(5 * time.Second):
		return false
	}
	setBridgeState(StatusConnecting)
	setBridgePhaseDetail(PhaseVkAuth, "Токен капчи отправлен, продолжаем VK auth…")
	return true
}

// solveCaptchaViaAppWebView waits for Flutter WebView to submit success_token.
// Used on Android instead of a localhost reverse proxy.
func solveCaptchaViaAppWebView(ctx context.Context, redirectURI string) (string, error) {
	if redirectURI == "" {
		return "", fmt.Errorf("empty captcha redirect_uri")
	}

	keyCh := make(chan string, 1)
	registerCaptchaKeyChannel(keyCh)
	defer unregisterCaptchaKeyChannel()

	setCaptchaRedirectURI(redirectURI)
	notifyCaptchaRequired(redirectURI)

	select {
	case token := <-keyCh:
		if token == "" {
			return "", fmt.Errorf("empty captcha token")
		}
		return token, nil
	case <-ctx.Done():
		return "", ctx.Err()
	}
}
