package vkturnproxy

import "sync"

var (
	captchaHandlerMu sync.RWMutex
	captchaHandler   func(localCaptchaURL string)
)

// SetCaptchaRequiredHandler registers a callback invoked when manual captcha is needed.
// The URL points at the local reverse proxy (http://127.0.0.1:8765/...).
func SetCaptchaRequiredHandler(fn func(localCaptchaURL string)) {
	captchaHandlerMu.Lock()
	captchaHandler = fn
	captchaHandlerMu.Unlock()
}

func notifyCaptchaRequired(localCaptchaURL string) {
	captchaHandlerMu.RLock()
	fn := captchaHandler
	captchaHandlerMu.RUnlock()
	if fn != nil {
		fn(localCaptchaURL)
	}
}
