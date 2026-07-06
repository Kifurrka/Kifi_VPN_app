package vkturnproxy

import (
	"net/http"
	"net/http/cookiejar"
)

// VkHTTPClient is the HTTP transport abstraction for VK API calls.
type VkHTTPClient interface {
	Do(req *http.Request) (*http.Response, error)
	CloseIdleConnections()
}

func applyBrowserProfile(req *http.Request, profile Profile) {
	req.Header.Set("User-Agent", profile.UserAgent)
	req.Header.Set("sec-ch-ua", profile.SecChUa)
	req.Header.Set("sec-ch-ua-mobile", profile.SecChUaMobile)
	req.Header.Set("sec-ch-ua-platform", profile.SecChUaPlatform)
	req.Header.Set("Accept-Language", "en-US,en;q=0.9")
	req.Header.Set("DNT", "1")
}

func newCookieJar() (*cookiejar.Jar, error) {
	return cookiejar.New(nil)
}
