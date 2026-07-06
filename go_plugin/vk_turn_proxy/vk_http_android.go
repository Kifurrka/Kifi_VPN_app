//go:build android

package vkturnproxy

import (
	"net/http"
	"strings"
	"time"
)

type androidHTTPClient struct {
	client *http.Client
}

func newVkHTTPClient(jar http.CookieJar) (VkHTTPClient, error) {
	transport := newAndroidTransport(false)
	client := &http.Client{
		Timeout:   20 * time.Second,
		Transport: transport,
		Jar:       jar,
	}
	return &androidHTTPClient{client: client}, nil
}

func (c *androidHTTPClient) Do(req *http.Request) (*http.Response, error) {
	resp, err := c.client.Do(req)
	if err == nil || !isTLSFingerprintError(err) {
		return resp, err
	}

	// Retry once with uTLS Chrome Mobile transport.
	utlsClient := &http.Client{
		Timeout:   20 * time.Second,
		Transport: newAndroidTransport(true),
		Jar:       c.client.Jar,
	}
	return utlsClient.Do(req)
}

func (c *androidHTTPClient) CloseIdleConnections() {
	c.client.CloseIdleConnections()
}

func isTLSFingerprintError(err error) bool {
	if err == nil {
		return false
	}
	msg := err.Error()
	return strings.Contains(msg, "tls: handshake failure") ||
		strings.Contains(msg, "tls: protocol version") ||
		strings.Contains(msg, "tls: internal error") ||
		strings.Contains(msg, "connection reset by peer") ||
		strings.Contains(msg, "EOF")
}
