//go:build !android

package vkturnproxy

import (
	"bytes"
	"io"
	"net"
	"net/http"
	"time"
	"unsafe"

	fhttp "github.com/bogdanfinn/fhttp"
	tlsclient "github.com/bogdanfinn/tls-client"
	"github.com/bogdanfinn/tls-client/profiles"
)

type tlsClientAdapter struct {
	inner tlsclient.HttpClient
}

func newVkHTTPClient(jar http.CookieJar) (VkHTTPClient, error) {
	var tlsJar tlsclient.CookieJar
	if jar != nil {
		if cj, ok := jar.(tlsclient.CookieJar); ok {
			tlsJar = cj
		}
	}
	if tlsJar == nil {
		tlsJar = tlsclient.NewCookieJar()
	}

	client, err := tlsclient.NewHttpClient(
		tlsclient.NewNoopLogger(),
		tlsclient.WithTimeoutSeconds(20),
		tlsclient.WithClientProfile(profiles.Chrome_146),
		tlsclient.WithCookieJar(tlsJar),
		tlsclient.WithDialer(netDialerDesktop()),
	)
	if err != nil {
		return nil, err
	}
	return &tlsClientAdapter{inner: client}, nil
}

func (a *tlsClientAdapter) Do(req *http.Request) (*http.Response, error) {
	freq, err := toFHTTPRequest(req)
	if err != nil {
		return nil, err
	}
	fresp, err := a.inner.Do(freq)
	if err != nil {
		return nil, err
	}
	return (*http.Response)(unsafe.Pointer(fresp)), nil
}

func (a *tlsClientAdapter) CloseIdleConnections() {
	a.inner.CloseIdleConnections()
}

func toFHTTPRequest(req *http.Request) (*fhttp.Request, error) {
	var body io.Reader
	if req.Body != nil {
		data, err := io.ReadAll(req.Body)
		if err != nil {
			return nil, err
		}
		_ = req.Body.Close()
		body = bytes.NewReader(data)
	}
	freq, err := fhttp.NewRequestWithContext(req.Context(), req.Method, req.URL.String(), body)
	if err != nil {
		return nil, err
	}
	freq.Host = req.Host
	freq.Header = make(fhttp.Header, len(req.Header))
	for k, vals := range req.Header {
		for _, v := range vals {
			freq.Header.Add(k, v)
		}
	}
	return freq, nil
}

func netDialerDesktop() net.Dialer {
	return net.Dialer{
		Timeout:   20 * time.Second,
		KeepAlive: 30 * time.Second,
	}
}
