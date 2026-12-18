package main

import (
	"bufio"
	"context"
	"encoding/base64"
	"encoding/binary"
	"encoding/json"
	"flag"
	"fmt"
	"io"
	"log/slog"
	"net"
	"net/http"
	"net/netip"
	"os"
	"os/exec"
	"os/signal"
	"path/filepath"
	"runtime"
	"strings"
	"sync"
	"syscall"
	"time"

	"github.com/bepass-org/warp-plus/psiphon"
	"golang.org/x/net/proxy"
)

const (
	defaultPropagationChannelID = "FFFFFFFFFFFFFFFF"
	defaultSponsorID            = "FFFFFFFFFFFFFFFF"
	defaultServerListURL        = "https://s3.amazonaws.com//psiphon/web/mjr4-p23r-puwl/server_list_compressed"
	defaultServerListSigKey     = "MIICIDANBgkqhkiG9w0BAQEFAAOCAg0AMIICCAKCAgEAt7Ls+/39r+T6zNW7GiVpJfzq/xvL9SBH" +
		"5rIFnk0RXYEYavax3WS6HOD35eTAqn8AniOwiH+DOkvgSKF2caqk/y1dfq47Pdymtwzp9ikpB1C5" +
		"OfAysXzBiwVJlCdajBKvBZDerV1cMvRzCKvKwRmvDmHgphQQ7WfXIGbRbmmk6opMBh3roE42Kcot" +
		"LFtqp0RRwLtcBRNtCdsrVsjiI1Lqz/lH+T61sGjSjQ3CHMuZYSQJZo/KrvzgQXpkaCTdbObxHqb6" +
		"/+i1qaVOfEsvjoiyzTxJADvSytVtcTjijhPEV6XskJVHE1Zgl+7rATr/pDQkw6DPCNBS1+Y6fy7G" +
		"stZALQXwEDN/qhQI9kWkHijT8ns+i1vGg00Mk/6J75arLhqcodWsdeG/M/moWgqQAnlZAGVtJI1O" +
		"geF5fsPpXu4kctOfuZlGjVZXQNW34aOzm8r8S0eVZitPlbhcPiR4gT/aSMz/wd8lZlzZYsje/Jr8" +
		"u/YtlwjjreZrGRmG8KMOzukV3lLmMppXFMvl4bxv6YFEmIuTsOhbLTwFgh7KYNjodLj/LsqRVfwz" +
		"31PgWQFTEPICV7GCvgVlPRxnofqKSjgTWI4mxDhBpVcATvaoBl1L/6WLbFvBsoAUBItWwctO2xal" +
		"KxF5szhGm8lccoc5MZr8kfE0uxMgsxz4er68iCID+rsCAQM="
)

var (
	cdnProtocols = []string{
		"FRONTED-MEEK-CDN-OSSH",
		"FRONTED-MEEK-CDN-HTTP-OSSH",
		"FRONTED-MEEK-CDN-QUIC-OSSH",
	}

	nonInproxyProtocols = []string{
		"SSH",
		"OSSH",
		"TLS-OSSH",
		"UNFRONTED-MEEK-OSSH",
		"UNFRONTED-MEEK-HTTPS-OSSH",
		"UNFRONTED-MEEK-SESSION-TICKET-OSSH",
		"QUIC-OSSH",
		"SHADOWSOCKS-OSSH",
		"FRONTED-MEEK-OSSH",
		"FRONTED-MEEK-CDN-OSSH",
		"FRONTED-MEEK-HTTP-OSSH",
		"FRONTED-MEEK-CDN-HTTP-OSSH",
		"FRONTED-MEEK-QUIC-OSSH",
		"FRONTED-MEEK-CDN-QUIC-OSSH",
	}

	chainedProtocols = []string{
		"SSH",
		"OSSH",
		"TLS-OSSH",
		"UNFRONTED-MEEK-OSSH",
		"UNFRONTED-MEEK-HTTPS-OSSH",
		"UNFRONTED-MEEK-SESSION-TICKET-OSSH",
		"SHADOWSOCKS-OSSH",
		"FRONTED-MEEK-OSSH",
		"FRONTED-MEEK-CDN-OSSH",
		"FRONTED-MEEK-HTTP-OSSH",
		"FRONTED-MEEK-CDN-HTTP-OSSH",
	}
)

// sanitize strips upstream branding so logs only report Astral Core.
func sanitize(s string) string {
	r := strings.NewReplacer(
		"Psiphon", "Astral Core",
		"psiphon", "astral",
		"PSIPHON", "ASTRAL",
	)
	return r.Replace(s)
}

type astralHandler struct {
	mu    sync.Mutex
	level slog.Level
}

func (h *astralHandler) Enabled(_ context.Context, lvl slog.Level) bool {
	return lvl >= h.level
}

func (h *astralHandler) Handle(_ context.Context, r slog.Record) error {
	var b strings.Builder
	b.WriteString("[astral] ")
	b.WriteString(sanitize(r.Message))
	r.Attrs(func(a slog.Attr) bool {
		b.WriteString(" ")
		b.WriteString(sanitize(a.Key))
		b.WriteString("=")
		b.WriteString(sanitize(a.Value.String()))
		return true
	})
	h.mu.Lock()
	fmt.Println(b.String())
	h.mu.Unlock()
	return nil
}

func (h *astralHandler) WithAttrs(_ []slog.Attr) slog.Handler { return h }
func (h *astralHandler) WithGroup(_ string) slog.Handler      { return h }

func splitList(raw string) []string {
	fields := strings.FieldsFunc(raw, func(r rune) bool {
		return r == ',' || r == ';' || r == ' ' || r == '\t' || r == '\n' || r == '\r'
	})
	out := make([]string, 0, len(fields))
	for _, f := range fields {
		f = strings.TrimSpace(f)
		if f != "" {
			out = append(out, f)
		}
	}
	return out
}

func findPsiphonBinary(explicit string) string {
	candidates := []string{}
	if s := strings.TrimSpace(explicit); s != "" {
		candidates = append(candidates, s)
	}
	for _, envKey := range []string{"ASTRAL_PSIPHON_BIN", "AETHER_PSIPHON_BIN"} {
		if v := strings.TrimSpace(os.Getenv(envKey)); v != "" {
			candidates = append(candidates, v)
		}
	}
	if exe, err := os.Executable(); err == nil {
		dir := filepath.Dir(exe)
		if runtime.GOOS == "windows" {
			candidates = append(candidates,
				filepath.Join(dir, "astral_core.exe"),
				filepath.Join(dir, "psiphon-tunnel-core.exe"),
				filepath.Join(dir, "pt", "psiphon-tunnel-core.exe"),
			)
		} else {
			candidates = append(candidates,
				filepath.Join(dir, "libpsiphon_tunnel_core.so"),
				filepath.Join(dir, "libpsiphon.so"),
				filepath.Join(dir, "astral_core"),
				filepath.Join(dir, "psiphon-tunnel-core"),
				filepath.Join(dir, "pt", "psiphon-tunnel-core"),
			)
		}
	}
	for _, c := range candidates {
		if info, err := os.Stat(c); err == nil && !info.IsDir() {
			return c
		}
	}
	return ""
}

func caStoreEnv() (string, string) {
	if os.Getenv("SSL_CERT_FILE") != "" || os.Getenv("SSL_CERT_DIR") != "" {
		return "", ""
	}
	files := []string{
		"/etc/ssl/certs/ca-certificates.crt",
		"/etc/pki/tls/certs/ca-bundle.crt",
		"/etc/ssl/cert.pem",
	}
	if prefix := os.Getenv("PREFIX"); prefix != "" {
		files = append([]string{filepath.Join(prefix, "etc/tls/cert.pem")}, files...)
	}
	for _, f := range files {
		if info, err := os.Stat(f); err == nil && !info.IsDir() {
			return "SSL_CERT_FILE", f
		}
	}
	dirs := []string{}
	for _, d := range []string{"/system/etc/security/cacerts", "/apex/com.android.conscrypt/cacerts"} {
		if info, err := os.Stat(d); err == nil && info.IsDir() {
			dirs = append(dirs, d)
		}
	}
	if len(dirs) > 0 {
		return "SSL_CERT_DIR", strings.Join(dirs, ":")
	}
	return "", ""
}

func clientPlatform() string {
	switch runtime.GOOS {
	case "windows":
		return "Windows_oryvex"
	case "darwin":
		return "macOS_oryvex"
	case "android":
		return "Android_oryvex"
	default:
		return "Linux_oryvex"
	}
}

func selectProtocols(chained bool, shape string) ([]string, bool) {
	isUDP := func(name string) bool {
		return strings.Contains(name, "QUIC") || strings.HasPrefix(name, "INPROXY")
	}
	if chained {
		switch shape {
		case "cdn", "fronted":
			out := make([]string, 0, len(cdnProtocols))
			for _, p := range cdnProtocols {
				if !isUDP(p) {
					out = append(out, p)
				}
			}
			return out, true
		case "direct", "plain":
			out := make([]string, 0, len(chainedProtocols))
			for _, p := range chainedProtocols {
				if !strings.HasPrefix(p, "FRONTED") {
					out = append(out, p)
				}
			}
			return out, true
		default:
			return chainedProtocols, true
		}
	}
	switch shape {
	case "cdn", "fronted":
		return cdnProtocols, true
	case "direct", "plain":
		out := make([]string, 0, len(nonInproxyProtocols))
		for _, p := range nonInproxyProtocols {
			if !strings.HasPrefix(p, "FRONTED") {
				out = append(out, p)
			}
		}
		return out, true
	default:
		return nonInproxyProtocols, false
	}
}

type psiphonNotice struct {
	NoticeType string         `json:"noticeType"`
	Data       map[string]any `json:"data"`
}

func buildAetherPsiphonConfig(
	stateDir string,
	socksAP netip.AddrPort,
	httpAP *netip.AddrPort,
	upstream string,
	region string,
	shape string,
	cdnSets []string,
	cdnIPs []string,
	cdnSNI []string,
) ([]byte, error) {
	cfg := map[string]any{
		"PropagationChannelId": defaultPropagationChannelID,
		"SponsorId":            defaultSponsorID,
		"ClientPlatform":       clientPlatform(),
		"ClientVersion":        "1",
		"RemoteServerListURLs": []map[string]string{
			{"URL": base64.StdEncoding.EncodeToString([]byte(defaultServerListURL))},
		},
		"RemoteServerListSignaturePublicKey":       defaultServerListSigKey,
		"InproxyTunnelProtocolPreferProbability":   0.0,
		"InproxyTunnelProtocolSelectionProbability": 0.0,
		"DataRootDirectory":                        stateDir,
		"LocalSocksProxyPort":                      int(socksAP.Port()),
		"EmitDiagnosticNotices":                    true,
		"EmitDiagnosticNetworkParameters":          true,
		"EmitServerAlerts":                         true,
		"EmitBytesTransferred":                     false,
	}

	// CDN fronting scan spec (matches Aether psiphon.rs put_cdn_fronting).
	if len(cdnIPs) > 0 {
		spec := map[string]any{"IPCandidates": cdnIPs}
		if len(cdnSNI) > 0 {
			spec["SNIServerNames"] = cdnSNI
		}
		cfg["FrontedMeekCDNScanSpec"] = spec
	}
	if len(cdnIPs) == 0 || len(cdnSets) > 0 {
		cfg["FrontedMeekCDNScanUseBuiltInSpec"] = true
	}
	if len(cdnSets) > 0 {
		cfg["FrontedMeekCDNScanBuiltInSets"] = cdnSets
	}

	chained := upstream != ""
	protos, disableTactics := selectProtocols(chained, shape)
	cfg["LimitTunnelProtocols"] = protos
	if disableTactics {
		cfg["DisableTactics"] = true
	}

	if socksAP.Addr().IsUnspecified() {
		cfg["ListenInterface"] = "any"
	}

	if httpAP != nil {
		cfg["LocalHttpProxyPort"] = int(httpAP.Port())
		cfg["DisableLocalHTTPProxy"] = false
	} else {
		cfg["DisableLocalHTTPProxy"] = true
	}

	if len(region) == 2 {
		cfg["EgressRegion"] = region
	}

	if chained {
		u := upstream
		if !strings.Contains(u, "://") {
			u = "socks5://" + u
		}
		cfg["UpstreamProxyURL"] = u
	}

	return json.Marshal(cfg)
}

func reportExitThroughSocks(socksAddr string) {
	dialer, err := proxy.SOCKS5("tcp", socksAddr, nil, proxy.Direct)
	if err != nil {
		return
	}
	transport := &http.Transport{
		DialContext: func(_ context.Context, network, addr string) (net.Conn, error) {
			return dialer.Dial(network, addr)
		},
	}
	client := &http.Client{Transport: transport, Timeout: 10 * time.Second}
	t0 := time.Now()
	resp, err := client.Get("http://www.cloudflare.com/cdn-cgi/trace")
	if err != nil {
		return
	}
	defer resp.Body.Close()
	body, err := io.ReadAll(io.LimitReader(resp.Body, 8192))
	if err != nil {
		return
	}
	rtt := time.Since(t0).Milliseconds()
	fields := map[string]string{}
	for _, line := range strings.Split(string(body), "\n") {
		if k, v, ok := strings.Cut(line, "="); ok {
			fields[strings.TrimSpace(k)] = strings.TrimSpace(v)
		}
	}
	parts := []string{}
	if ip := fields["ip"]; ip != "" {
		parts = append(parts, ip)
	}
	loc, colo := fields["loc"], fields["colo"]
	switch {
	case loc != "" && colo != "":
		parts = append(parts, fmt.Sprintf("%s via %s", loc, colo))
	case loc != "":
		parts = append(parts, loc)
	case colo != "":
		parts = append(parts, colo)
	}
	parts = append(parts, fmt.Sprintf("%dms to cloudflare", rtt))
	fmt.Printf("[+] astral exit: %s\n", strings.Join(parts, ", "))
}

func runPsiphonTunnelCore(
	ctx context.Context,
	psiphonBin string,
	stateDir string,
	socksAP netip.AddrPort,
	httpAP *netip.AddrPort,
	upstream string,
	region string,
	shape string,
	cdnSets []string,
	cdnIPs []string,
	cdnSNI []string,
	entriesPath string,
	readyTimeout time.Duration,
) error {
	cfgBytes, err := buildAetherPsiphonConfig(
		stateDir, socksAP, httpAP, upstream, region, shape, cdnSets, cdnIPs, cdnSNI,
	)
	if err != nil {
		return fmt.Errorf("config encode failed: %w", err)
	}
	cfgPath := filepath.Join(stateDir, "astral-psiphon.json")
	if err := os.WriteFile(cfgPath, cfgBytes, 0o600); err != nil {
		return fmt.Errorf("config write failed: %w", err)
	}

	cmdArgs := []string{
		"-config", cfgPath,
		"-dataRootDirectory", stateDir,
	}
	if entriesPath != "" {
		if info, statErr := os.Stat(entriesPath); statErr == nil && !info.IsDir() && info.Size() > 100 {
			cmdArgs = append(cmdArgs, "-serverList", entriesPath)
			fmt.Printf("[*] astral: preloaded signed server entries (%d bytes)\n", info.Size())
		}
	}

	fmt.Printf("[*] astral: shape=%s%s\n", shape, func() string {
		if upstream != "" {
			return ", dialled through carrier proxy (TCP-only protocols, tactics off)"
		}
		return ""
	}())

	cmd := exec.CommandContext(ctx, psiphonBin, cmdArgs...)
	cmd.Stdin = nil
	cmd.Env = append([]string{}, os.Environ()...)
	if k, v := caStoreEnv(); k != "" {
		cmd.Env = append(cmd.Env, k+"="+v)
		fmt.Printf("[*] astral: using CA store %s=%s\n", k, v)
	}

	stdoutPipe, err := cmd.StdoutPipe()
	if err != nil {
		return err
	}
	stderrPipe, err := cmd.StderrPipe()
	if err != nil {
		return err
	}
	if err := cmd.Start(); err != nil {
		return fmt.Errorf("failed to start tunnel core: %w", err)
	}

	// Drain stdout silently in background.
	go func() {
		sc := bufio.NewScanner(stdoutPipe)
		sc.Buffer(make([]byte, 64*1024), 512*1024)
		for sc.Scan() {
		}
	}()

	readyCh := make(chan struct{})
	errCh := make(chan error, 1)
	var readyOnce sync.Once
	var boundSocksPort int
	var boundHttpPort int
	var tunnelled bool

	go func() {
		sc := bufio.NewScanner(stderrPipe)
		sc.Buffer(make([]byte, 64*1024), 1024*1024)
		for sc.Scan() {
			line := sc.Text()
			var notice psiphonNotice
			if jErr := json.Unmarshal([]byte(line), &notice); jErr != nil {
				continue
			}
			switch notice.NoticeType {
			case "ListeningSocksProxyPort":
				if p, ok := notice.Data["port"].(float64); ok && p > 0 {
					boundSocksPort = int(p)
				}
			case "ListeningHttpProxyPort":
				if p, ok := notice.Data["port"].(float64); ok && p > 0 {
					boundHttpPort = int(p)
				}
			case "Tunnels":
				if c, ok := notice.Data["count"].(float64); ok {
					if c > 0 {
						tunnelled = true
					} else if tunnelled {
						fmt.Println("[-] astral lost its tunnel; reconnecting")
						tunnelled = false
					}
				}
			case "ConnectedServer":
				if ip, ok := notice.Data["ipAddress"].(string); ok && ip != "" {
					fmt.Printf("[+] astral reached a server at %s\n", ip)
				}
			case "AvailableEgressRegions":
				if arr, ok := notice.Data["regions"].([]any); ok && len(arr) > 0 {
					regs := make([]string, 0, len(arr))
					for _, r := range arr {
						if s, ok := r.(string); ok {
							regs = append(regs, s)
						}
					}
					if len(regs) > 0 {
						fmt.Printf("[*] astral can leave from: %s\n", strings.Join(regs, " "))
					}
				}
			case "Warning", "Alert", "Error", "InternalError":
				msg, _ := notice.Data["message"].(string)
				if msg == "" {
					continue
				}
				if strings.Contains(msg, "DSL fetch failed") ||
					strings.Contains(msg, "no broker specs") ||
					strings.Contains(msg, "tactics request aborted: no capable servers") ||
					strings.Contains(msg, "MeekConn") ||
					strings.Contains(msg, "relayRoundTrip") ||
					strings.Contains(msg, "unexpected status code: 404") {
					continue
				}
				fmt.Printf("[-] astral: %s\n", sanitize(msg))
			}

			if tunnelled && boundSocksPort > 0 {
				readyOnce.Do(func() { close(readyCh) })
			}
		}
		errCh <- cmd.Wait()
	}()

	timer := time.NewTimer(readyTimeout)
	defer timer.Stop()

	select {
	case <-readyCh:
		dialHost := socksAP.Addr().String()
		if socksAP.Addr().IsUnspecified() {
			dialHost = "127.0.0.1"
		}
		actualSocks := fmt.Sprintf("%s:%d", dialHost, boundSocksPort)
		if httpAP != nil && boundHttpPort > 0 {
			fmt.Printf("[+] http proxy listening on %s:%d\n", dialHost, boundHttpPort)
		}
		fmt.Printf("[+] socks5 server listening on %s\n", actualSocks)
		fmt.Println("[+] astral core tunnel ready")
		go reportExitThroughSocks(actualSocks)
	case wErr := <-errCh:
		if ctx.Err() != nil {
			return nil
		}
		return fmt.Errorf("tunnel core stopped before ready: %v", wErr)
	case <-timer.C:
		_ = cmd.Process.Kill()
		return fmt.Errorf("tunnel did not become ready within %s", readyTimeout)
	case <-ctx.Done():
		_ = cmd.Process.Kill()
		return nil
	}

	select {
	case wErr := <-errCh:
		if ctx.Err() != nil {
			return nil
		}
		return fmt.Errorf("tunnel core exited: %v", wErr)
	case <-ctx.Done():
		_ = cmd.Process.Kill()
		return nil
	}
}

// startDirectSocks5 starts a minimal local SOCKS5 forwarder for fallback Astral-Only mode
// (no outer carrier) when psiphon-tunnel-core binary is not bundled.
func startDirectSocks5(ctx context.Context) (netip.AddrPort, error) {
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		return netip.AddrPort{}, err
	}
	go func() {
		<-ctx.Done()
		_ = ln.Close()
	}()
	go func() {
		for {
			c, err := ln.Accept()
			if err != nil {
				return
			}
			go handleDirectSocks5(c)
		}
	}()
	return netip.MustParseAddrPort(ln.Addr().String()), nil
}

func handleDirectSocks5(c net.Conn) {
	defer c.Close()
	buf := make([]byte, 260)
	if _, err := io.ReadFull(c, buf[:2]); err != nil || buf[0] != 5 {
		return
	}
	nMethods := int(buf[1])
	if _, err := io.ReadFull(c, buf[:nMethods]); err != nil {
		return
	}
	if _, err := c.Write([]byte{5, 0}); err != nil {
		return
	}
	if _, err := io.ReadFull(c, buf[:4]); err != nil || buf[0] != 5 || buf[1] != 1 {
		return
	}
	var host string
	switch buf[3] {
	case 1:
		if _, err := io.ReadFull(c, buf[:4]); err != nil {
			return
		}
		host = net.IP(buf[:4]).String()
	case 3:
		if _, err := io.ReadFull(c, buf[:1]); err != nil {
			return
		}
		dlen := int(buf[0])
		if _, err := io.ReadFull(c, buf[:dlen]); err != nil {
			return
		}
		host = string(buf[:dlen])
	case 4:
		if _, err := io.ReadFull(c, buf[:16]); err != nil {
			return
		}
		host = net.IP(buf[:16]).String()
	default:
		return
	}
	if _, err := io.ReadFull(c, buf[:2]); err != nil {
		return
	}
	port := binary.BigEndian.Uint16(buf[:2])
	target := net.JoinHostPort(host, fmt.Sprintf("%d", port))
	remote, err := net.DialTimeout("tcp", target, 15*time.Second)
	if err != nil {
		_, _ = c.Write([]byte{5, 5, 0, 1, 0, 0, 0, 0, 0, 0})
		return
	}
	defer remote.Close()
	_, _ = c.Write([]byte{5, 0, 0, 1, 0, 0, 0, 0, 0, 0})
	var wg sync.WaitGroup
	wg.Add(2)
	go func() {
		defer wg.Done()
		_, _ = io.Copy(remote, c)
	}()
	go func() {
		defer wg.Done()
		_, _ = io.Copy(c, remote)
	}()
	wg.Wait()
}

// startHTTPBridge exposes an HTTP/HTTPS CONNECT proxy forwarding into the local SOCKS5 port.
func startHTTPBridge(ctx context.Context, httpAddr, socksAddr string) error {
	dialer, err := proxy.SOCKS5("tcp", socksAddr, nil, proxy.Direct)
	if err != nil {
		return err
	}
	ln, err := net.Listen("tcp", httpAddr)
	if err != nil {
		return err
	}
	srv := &http.Server{
		Handler: http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			if r.Method == http.MethodConnect {
				dest, err := dialer.Dial("tcp", r.Host)
				if err != nil {
					http.Error(w, err.Error(), http.StatusBadGateway)
					return
				}
				hj, ok := w.(http.Hijacker)
				if !ok {
					_ = dest.Close()
					http.Error(w, "hijack unsupported", http.StatusInternalServerError)
					return
				}
				clientConn, _, err := hj.Hijack()
				if err != nil {
					_ = dest.Close()
					return
				}
				_, _ = clientConn.Write([]byte("HTTP/1.1 200 Connection Established\r\n\r\n"))
				go func() {
					defer dest.Close()
					defer clientConn.Close()
					_, _ = io.Copy(dest, clientConn)
				}()
				go func() {
					defer dest.Close()
					defer clientConn.Close()
					_, _ = io.Copy(clientConn, dest)
				}()
				return
			}
			targetHost := r.Host
			if !strings.Contains(targetHost, ":") {
				targetHost += ":80"
			}
			dest, err := dialer.Dial("tcp", targetHost)
			if err != nil {
				http.Error(w, err.Error(), http.StatusBadGateway)
				return
			}
			defer dest.Close()
			if err := r.Write(dest); err != nil {
				http.Error(w, err.Error(), http.StatusBadGateway)
				return
			}
			resp, err := http.ReadResponse(bufio.NewReader(dest), r)
			if err != nil {
				http.Error(w, err.Error(), http.StatusBadGateway)
				return
			}
			defer resp.Body.Close()
			for k, vals := range resp.Header {
				for _, v := range vals {
					w.Header().Add(k, v)
				}
			}
			w.WriteHeader(resp.StatusCode)
			_, _ = io.Copy(w, resp.Body)
		}),
	}
	go func() {
		<-ctx.Done()
		_ = srv.Close()
	}()
	go func() {
		_ = srv.Serve(ln)
	}()
	return nil
}

func main() {
	for _, k := range []string{"HTTP_PROXY", "HTTPS_PROXY", "ALL_PROXY", "http_proxy", "https_proxy", "all_proxy"} {
		_ = os.Unsetenv(k)
	}
	listenAddr := flag.String("listen", "127.0.0.1:10808", "Local SOCKS5 listen address")
	httpListen := flag.String("http-listen", "", "Optional local HTTP proxy listen address")
	upstream := flag.String("upstream", "", "Optional upstream SOCKS5 proxy address (host:port)")
	country := flag.String("country", "", "Exit country ISO code (empty for Auto)")
	dataDir := flag.String("data-dir", ".", "Persistent data directory")
	psiphonBinFlag := flag.String("psiphon-bin", "", "Path to native psiphon-tunnel-core binary")
	serverEntries := flag.String("server-entries", "", "Path to unpacked psiphon server entries list")
	shapeFlag := flag.String("mode", "auto", "Psiphon transport shape: auto | cdn | direct")
	cdnSetsFlag := flag.String("cdn-sets", "", "Optional comma-separated built-in CDN fronting sets")
	cdnIPsFlag := flag.String("cdn-ips", "", "Optional comma-separated CDN fronting IP candidates")
	cdnSNIFlag := flag.String("cdn-sni", "", "Optional comma-separated CDN fronting SNI server names")
	readySecs := flag.Int("ready-secs", 180, "Max seconds to wait for tunnel establishment")
	flag.Parse()

	if err := os.MkdirAll(*dataDir, 0o755); err != nil {
		fmt.Fprintf(os.Stderr, "[-] astral: cannot create data dir: %v\n", err)
		os.Exit(1)
	}

	socksAP, err := netip.ParseAddrPort(strings.TrimSpace(*listenAddr))
	if err != nil {
		fmt.Fprintf(os.Stderr, "[-] astral: invalid --listen address: %v\n", err)
		os.Exit(1)
	}

	var httpAP *netip.AddrPort
	if hl := strings.TrimSpace(*httpListen); hl != "" {
		parsed, pErr := netip.ParseAddrPort(hl)
		if pErr != nil {
			fmt.Fprintf(os.Stderr, "[-] astral: invalid --http-listen address: %v\n", pErr)
			os.Exit(1)
		}
		httpAP = &parsed
	}

	ctx, cancel := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer cancel()

	reg := strings.ToUpper(strings.TrimSpace(*country))
	if reg == "" || reg == "AUTO" || len(reg) != 2 {
		reg = ""
		fmt.Println("[*] astral: selecting fastest exit region (Auto)")
	} else {
		fmt.Printf("[*] astral: targeting exit region %s\n", reg)
	}

	shape := strings.ToLower(strings.TrimSpace(*shapeFlag))
	if shape == "" {
		shape = "auto"
	}
	timeout := time.Duration(*readySecs) * time.Second
	if timeout <= 0 {
		timeout = 180 * time.Second
	}

	// Primary Aether-parity path: drive native psiphon-tunnel-core directly with
	// full CDN fronting, TCP-only chained protocol filtering, DisableTactics,
	// Inproxy suppression, pre-bundled server entries, and exit region verification.
	if bin := findPsiphonBinary(*psiphonBinFlag); bin != "" {
		u := strings.TrimSpace(*upstream)
		if u != "" {
			fmt.Printf("[*] astral: chaining via carrier upstream %s\n", u)
		} else {
			fmt.Println("[*] astral: running native Astral Core (direct)")
		}
		err := runPsiphonTunnelCore(
			ctx,
			bin,
			*dataDir,
			socksAP,
			httpAP,
			u,
			reg,
			shape,
			splitList(*cdnSetsFlag),
			splitList(*cdnIPsFlag),
			splitList(*cdnSNIFlag),
			strings.TrimSpace(*serverEntries),
			timeout,
		)
		if err != nil {
			fmt.Fprintf(os.Stderr, "[-] astral: %s\n", sanitize(err.Error()))
			os.Exit(1)
		}
		return
	}

	// Fallback path when native psiphon-tunnel-core binary is absent.
	var upstreamAP netip.AddrPort
	if u := strings.TrimSpace(*upstream); u != "" {
		u = strings.TrimPrefix(u, "socks5://")
		upstreamAP, err = netip.ParseAddrPort(u)
		if err != nil {
			fmt.Fprintf(os.Stderr, "[-] astral: invalid --upstream address: %v\n", err)
			os.Exit(1)
		}
		fmt.Printf("[*] astral: chaining via carrier upstream %s\n", upstreamAP.String())
	} else {
		upstreamAP, err = startDirectSocks5(ctx)
		if err != nil {
			fmt.Fprintf(os.Stderr, "[-] astral: direct bridge failed: %v\n", err)
			os.Exit(1)
		}
		fmt.Println("[*] astral: running in Astral Core Only mode (embedded fallback)")
	}

	logger := slog.New(&astralHandler{level: slog.LevelInfo})
	const maxAttempts = 3
	started := false
	for attempt := 1; attempt <= maxAttempts; attempt++ {
		runStoreDir := filepath.Join(*dataDir, fmt.Sprintf("db-%d-%d", os.Getpid(), attempt))
		_ = os.MkdirAll(runStoreDir, 0o755)
		attemptCtx, attemptCancel := context.WithCancel(ctx)
		runCh := make(chan error, 1)
		go func() {
			runCh <- psiphon.RunPsiphon(attemptCtx, logger, upstreamAP, runStoreDir, socksAP, reg)
		}()
		var runErr error
		select {
		case runErr = <-runCh:
			if runErr != nil {
				attemptCancel()
			}
		case <-time.After(45 * time.Second):
			attemptCancel()
			runErr = fmt.Errorf("handshake timeout after 45s")
		case <-ctx.Done():
			attemptCancel()
			return
		}
		if runErr == nil {
			started = true
			break
		}
		if ctx.Err() != nil {
			return
		}
		msg := sanitize(runErr.Error())
		if attempt < maxAttempts && strings.Contains(strings.ToLower(msg), "timeout") {
			fmt.Printf("[!] astral: handshake attempt %d/%d timed out (%s); retrying...\n", attempt, maxAttempts, msg)
			select {
			case <-ctx.Done():
				return
			case <-time.After(2 * time.Second):
			}
			continue
		}
		fmt.Fprintf(os.Stderr, "[-] astral: %s\n", msg)
		os.Exit(1)
	}
	if !started {
		if ctx.Err() != nil {
			return
		}
		os.Exit(1)
	}

	listenDeadline := time.Now().Add(15 * time.Second)
	socksReady := false
	for time.Now().Before(listenDeadline) {
		if ctx.Err() != nil {
			return
		}
		if c, derr := net.DialTimeout("tcp", socksAP.String(), 800*time.Millisecond); derr == nil {
			_ = c.Close()
			socksReady = true
			break
		}
		select {
		case <-ctx.Done():
			return
		case <-time.After(200 * time.Millisecond):
		}
	}
	if !socksReady {
		fmt.Fprintf(os.Stderr, "[-] astral: socks5 listener did not open on %s\n", socksAP.String())
		os.Exit(1)
	}

	if httpAP != nil {
		if err := startHTTPBridge(ctx, httpAP.String(), socksAP.String()); err != nil {
			fmt.Fprintf(os.Stderr, "[-] astral: http proxy failed on %s: %v\n", httpAP.String(), err)
			os.Exit(1)
		}
		fmt.Printf("[+] http proxy listening on %s\n", httpAP.String())
	}

	fmt.Printf("[+] socks5 server listening on %s\n", socksAP.String())
	fmt.Println("[+] astral core tunnel ready")
	go reportExitThroughSocks(socksAP.String())
	<-ctx.Done()
}
