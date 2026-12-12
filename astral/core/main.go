package main

import (
	"bufio"
	"context"
	"encoding/binary"
	"flag"
	"fmt"
	"io"
	"log/slog"
	"net"
	"net/http"
	"net/netip"
	"os"
	"os/signal"
	"path/filepath"
	"strings"
	"sync"
	"syscall"
	"time"

	"github.com/bepass-org/warp-plus/psiphon"
	"golang.org/x/net/proxy"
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

// startDirectSocks5 starts a minimal local SOCKS5 forwarder for Astral-Only mode
// (no outer carrier) so the tunnel core always receives a valid upstream AddrPort.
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
	listenAddr := flag.String("listen", "127.0.0.1:10808", "Local SOCKS5 listen address")
	httpListen := flag.String("http-listen", "", "Optional local HTTP proxy listen address")
	upstream := flag.String("upstream", "", "Optional upstream SOCKS5 proxy address (host:port)")
	country := flag.String("country", "", "Exit country ISO code (empty for Auto)")
	dataDir := flag.String("data-dir", ".", "Persistent data directory")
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

	ctx, cancel := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer cancel()

	var upstreamAP netip.AddrPort
	if u := strings.TrimSpace(*upstream); u != "" {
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
		fmt.Println("[*] astral: running in Astral Core Only mode (direct)")
	}

	reg := strings.ToUpper(strings.TrimSpace(*country))
	if reg == "" || reg == "AUTO" {
		reg = ""
		fmt.Println("[*] astral: selecting fastest exit region (Auto)")
	} else {
		fmt.Printf("[*] astral: targeting exit region %s\n", reg)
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
		var err error
		select {
		case err = <-runCh:
			if err != nil {
				attemptCancel()
			}
		case <-time.After(45 * time.Second):
			attemptCancel()
			err = fmt.Errorf("handshake timeout after 45s")
		case <-ctx.Done():
			attemptCancel()
			return
		}
		if err == nil {
			started = true
			break
		}
		if ctx.Err() != nil {
			return
		}
		msg := sanitize(err.Error())
		if attempt < maxAttempts && strings.Contains(strings.ToLower(msg), "timeout") {
			fmt.Printf("[!] astral: handshake attempt %d/%d timed out (%s); retrying with warm datastore...\n", attempt, maxAttempts, msg)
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

	// Verify the local SOCKS5 port is accepting connections before exposing the HTTP
	// bridge and signaling readiness (matching OryvexPulse's connect lifecycle).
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

	if hl := strings.TrimSpace(*httpListen); hl != "" {
		if err := startHTTPBridge(ctx, hl, socksAP.String()); err != nil {
			fmt.Fprintf(os.Stderr, "[-] astral: http proxy failed on %s: %v\n", hl, err)
			os.Exit(1)
		}
		fmt.Printf("[+] http proxy listening on %s\n", hl)
	}

	fmt.Printf("[+] socks5 server listening on %s\n", socksAP.String())
	fmt.Println("[+] astral core tunnel ready")

	// psiphon.RunPsiphon returns nil as soon as the tunnel establishes; keep the
	// process alive until SIGINT/SIGTERM so the tunnel and HTTP bridge stay up.
	<-ctx.Done()
}
