import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// The answer to one [HttpsGet.fetch].
class HttpsReply {
  const HttpsReply(this.statusCode, this.headers, this.body);

  final int statusCode;

  /// Response headers, names lowercased.
  final Map<String, String> headers;
  final String body;

  bool get ok => statusCode >= 200 && statusCode < 300;
}

/// Binary response for [HttpsGet.fetchBytes] (e.g. PNG/SVG icons and live text files).
class HttpsBytesReply {
  const HttpsBytesReply(this.statusCode, this.headers, this.bodyBytes);

  final int statusCode;
  final Map<String, String> headers;
  final Uint8List bodyBytes;

  bool get ok => statusCode >= 200 && statusCode < 300;
  String get body => utf8.decode(bodyBytes, allowMalformed: true);
}

/// Reliable HTTPS GET supporting both direct connections (via native [HttpClient]
/// with Happy Eyeballs, proper Content-Length/chunked/gzip/redirect handling, and
/// `DIRECT` proxy bypass) and tunnelled connections through the core's local SOCKS5 port
/// via [RawSocket] + [RawSecureSocket.secure] (preserving the active stream subscription).
class HttpsGet {
  HttpsGet._();

  static const _maxBody = 4 * 1024 * 1024;

  /// Probes a plain HTTP URL through a local HTTP proxy (e.g. Astral's local
  /// HTTP proxy listener) and returns round-trip latency in milliseconds, or
  /// null on failure.
  static Future<int?> probeViaHttpProxy(
    String url, {
    required int proxyPort,
    Duration timeout = const Duration(seconds: 6),
  }) async {
    final uri = Uri.tryParse(url);
    if (uri == null || proxyPort <= 0) return null;
    final client = HttpClient();
    client.connectionTimeout = timeout;
    client.findProxy = (_) => 'PROXY 127.0.0.1:$proxyPort';
    try {
      final sw = Stopwatch()..start();
      final req = await client.getUrl(uri).timeout(timeout);
      req.headers.set(HttpHeaders.connectionHeader, 'close');
      final resp = await req.close().timeout(timeout);
      await resp.drain<void>().timeout(timeout);
      sw.stop();
      if (resp.statusCode >= 200 && resp.statusCode < 400) {
        return sw.elapsedMilliseconds.clamp(1, 60000);
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  static Future<HttpsReply> fetch(
    String host,
    String path, {
    int? socksPort,
    Map<String, String> headers = const {},
    Duration timeout = const Duration(seconds: 12),
  }) async {
    final reply = await fetchBytes(
      host,
      path,
      socksPort: socksPort,
      headers: headers,
      timeout: timeout,
    );
    return HttpsReply(reply.statusCode, reply.headers, reply.body);
  }

  static Future<HttpsBytesReply> fetchBytes(
    String host,
    String path, {
    int? socksPort,
    Map<String, String> headers = const {},
    Duration timeout = const Duration(seconds: 12),
  }) async {
    if (socksPort == null) {
      return _fetchDirectHttpClient(host, path, headers: headers, timeout: timeout);
    }
    return _fetchViaSocks(host, path, socksPort: socksPort, headers: headers, timeout: timeout);
  }


  /// V2rayN-style Real Delay measurement (2-pass HTTP Keep-Alive `/generate_204`).
  ///
  /// Pass 1 warms up the SOCKS5/TCP/TLS connection; Pass 2 reuses the exact same
  /// open TLS socket and measures ONLY the true 1-RTT HTTP response headers time
  /// (equivalent to v2rayN's `GetRealPingTime` with `ResponseHeadersRead` and
  /// `for (i = 0; i < 2; i++)` keeping the faster valid delay).
  /// Returns latency in milliseconds, or `null` on failure/timeout.
  /// v2rayN / v2rayNG-identical Real Delay measurement from a full HTTPS URL.
  /// Runs 2 sequential HTTP/1.1 keep-alive GET requests (Pass 1 warms TCP+TLS,
  /// Pass 2 measures pure 1-RTT delay after [interPassDelay]) and returns
  /// `min(pass1, pass2)` in milliseconds, strictly accepting HTTP 200 or 204 only.
  static Future<int?> measureRealPingUrl(
    String url, {
    int? socksPort,
    Duration timeout = const Duration(seconds: 12),
    Duration interPassDelay = const Duration(milliseconds: 100),
  }) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || uri.host.isEmpty) return null;
    final path = uri.path.isEmpty ? '/generate_204' : (uri.hasQuery ? '${uri.path}?${uri.query}' : uri.path);
    return measureRealPing(
      uri.host,
      path,
      socksPort: socksPort,
      timeout: timeout,
      interPassDelay: interPassDelay,
    );
  }

  static Future<int?> measureRealPing(
    String host,
    String path, {
    int? socksPort,
    Duration timeout = const Duration(seconds: 12),
    Duration interPassDelay = const Duration(milliseconds: 100),
  }) async {
    if (socksPort == null) {
      return _measureRealPingDirect(host, path, timeout: timeout, interPassDelay: interPassDelay);
    }
    return _measureRealPingViaSocks(host, path, socksPort: socksPort, timeout: timeout, interPassDelay: interPassDelay);
  }

  static Future<int?> _measureRealPingDirect(
    String host,
    String path, {
    required Duration timeout,
    Duration interPassDelay = const Duration(milliseconds: 100),
  }) async {
    final client = HttpClient()
      ..connectionTimeout = timeout
      ..idleTimeout = const Duration(seconds: 6)
      ..maxConnectionsPerHost = 1
      ..autoUncompress = false
      ..findProxy = (_) => 'DIRECT';
    try {
      final cleanPath = path.startsWith('/') ? path : '/$path';
      final uri = Uri.parse('https://$host$cleanPath');
      int? bestMs;

      for (var pass = 0; pass < 2; pass++) {
        final sw = Stopwatch()..start();
        try {
          final req = await client.getUrl(uri).timeout(timeout);
          req.persistentConnection = true;
          req.followRedirects = false;
          req.headers.set(HttpHeaders.acceptHeader, '*/*');
          req.headers.set(HttpHeaders.userAgentHeader, 'OryvexVPN/2.0');
          final res = await req.close().timeout(timeout);
          sw.stop();
          // v2rayNG / v2rayN strict check: accept ONLY 200 OK or 204 No Content (reject 3xx ISP hijack).
          final ok = res.statusCode == HttpStatus.ok || res.statusCode == HttpStatus.noContent;
          // Drain body immediately so HttpClient keeps the TLS socket pooled for Pass 2.
          await res.drain<void>().timeout(const Duration(seconds: 2));
          if (ok) {
            final ms = sw.elapsedMilliseconds.clamp(1, 9999);
            if (bestMs == null || ms < bestMs) bestMs = ms;
            if (pass == 0 && interPassDelay > Duration.zero) {
              await Future<void>.delayed(interPassDelay);
            }
          } else {
            break;
          }
        } catch (_) {
          sw.stop();
          if (pass == 0) return null;
        }
      }
      return bestMs;
    } finally {
      client.close(force: true);
    }
  }

  static Future<int?> _measureRealPingViaSocks(
    String host,
    String path, {
    required int socksPort,
    required Duration timeout,
    Duration interPassDelay = const Duration(milliseconds: 100),
  }) async {
    RawSocket? raw;
    RawSecureSocket? tls;
    _RawSocketReader? proxyReader;
    Timer? watchdog;

    void kill() {
      try {
        tls?.close();
      } catch (_) {}
      try {
        raw?.close();
      } catch (_) {}
    }

    try {
      final totalTimeout = Duration(milliseconds: timeout.inMilliseconds * 2 + 1500);
      raw = await RawSocket.connect(
        InternetAddress.loopbackIPv4,
        socksPort,
        timeout: const Duration(seconds: 3),
      );
      watchdog = Timer(totalTimeout, kill);

      proxyReader = _RawSocketReader(raw);
      await _socksConnectRaw(raw, proxyReader, host, 443).timeout(timeout);

      final sub = proxyReader.detachSubscription();
      proxyReader = null;

      final handshakeSw = Stopwatch()..start();
      tls = await RawSecureSocket.secure(
        raw,
        subscription: sub,
        host: host,
        supportedProtocols: const ['http/1.1'],
      ).timeout(timeout);

      final cleanPath = path.startsWith('/') ? path : '/$path';
      final reqStr = 'GET $cleanPath HTTP/1.1\r\n'
          'Host: $host\r\n'
          'User-Agent: OryvexVPN/2.0\r\n'
          'Accept: */*\r\n'
          'Accept-Encoding: identity\r\n'
          'Connection: keep-alive\r\n\r\n';
      final reqBytes = utf8.encode(reqStr);

      // Run 2 sequential HTTP requests on the SAME warmed TLS keep-alive socket.
      return await _twoPassKeepAlivePing(
        tls,
        reqBytes,
        pass1WarmupSw: handshakeSw,
        perPassTimeout: timeout,
        interPassDelay: interPassDelay,
      );
    } catch (_) {
      return null;
    } finally {
      watchdog?.cancel();
      await proxyReader?.cancel();
      kill();
    }
  }

  static Future<int?> _twoPassKeepAlivePing(
    RawSecureSocket tls,
    List<int> reqBytes, {
    required Stopwatch pass1WarmupSw,
    required Duration perPassTimeout,
    Duration interPassDelay = const Duration(milliseconds: 100),
  }) {
    final completer = Completer<int?>();
    final buf = <int>[];
    var pass = 0; // 0 = warm-up, 1 = measured 1-RTT on warmed TLS socket
    var writeOffset = 0;
    int? pass1Ms;
    final pass2Sw = Stopwatch();
    Timer? passTimer;
    late StreamSubscription<RawSocketEvent> sub;

    void done(int? value) {
      if (completer.isCompleted) return;
      passTimer?.cancel();
      sub.cancel();
      completer.complete(value);
    }

    void armPassTimer() {
      passTimer?.cancel();
      passTimer = Timer(perPassTimeout, () => done(pass1Ms));
    }

    void pumpWrite() {
      while (writeOffset < reqBytes.length) {
        final n = tls.write(reqBytes, writeOffset, reqBytes.length - writeOffset);
        if (n <= 0) {
          tls.writeEventsEnabled = true;
          return;
        }
        writeOffset += n;
      }
      tls.writeEventsEnabled = false;
    }

    int findHeaderEnd(List<int> b) {
      for (var i = 0; i + 3 < b.length; i++) {
        if (b[i] == 13 && b[i + 1] == 10 && b[i + 2] == 13 && b[i + 3] == 10) {
          return i + 4;
        }
      }
      return -1;
    }

    int parseStatusCode(List<int> b, int headerEnd) {
      var lineEnd = 0;
      while (lineEnd < headerEnd && b[lineEnd] != 13 && b[lineEnd] != 10) {
        lineEnd++;
      }
      final line = ascii.decode(b.sublist(0, lineEnd), allowInvalid: true);
      final parts = line.split(' ');
      if (parts.length < 2) return 0;
      return int.tryParse(parts[1]) ?? 0;
    }

    int parseContentLength(List<int> b, int headerEnd) {
      final headerText = ascii.decode(b.sublist(0, headerEnd), allowInvalid: true).toLowerCase();
      final m = RegExp(r'content-length:\s*(\d+)').firstMatch(headerText);
      if (m == null) return 0;
      return int.tryParse(m.group(1)!) ?? 0;
    }

    bool serverWantsClose(List<int> b, int headerEnd) {
      final headerText = ascii.decode(b.sublist(0, headerEnd), allowInvalid: true).toLowerCase();
      return headerText.contains('connection: close');
    }

    sub = tls.listen(
      (event) {
        if (completer.isCompleted) return;
        if (event == RawSocketEvent.write) {
          pumpWrite();
          return;
        }
        if (event == RawSocketEvent.read) {
          final chunk = tls.read();
          if (chunk == null || chunk.isEmpty) return;
          buf.addAll(chunk);

          final hdrEnd = findHeaderEnd(buf);
          if (hdrEnd < 0) {
            if (buf.length > 16384) done(pass1Ms);
            return;
          }

          final status = parseStatusCode(buf, hdrEnd);
          // v2rayNG / v2rayN strict check: accept ONLY 200 OK or 204 No Content (reject 3xx ISP hijack).
          final ok = status == 200 || status == 204;
          if (!ok) {
            done(pass1Ms);
            return;
          }

          if (pass == 0) {
            // Wait for any tiny body (for /generate_204, content-length is 0) before Pass 2.
            final cl = parseContentLength(buf, hdrEnd);
            if (buf.length < hdrEnd + cl) return;

            pass1WarmupSw.stop();
            pass1Ms = pass1WarmupSw.elapsedMilliseconds.clamp(1, 9999);

            // If server refused keep-alive, return pass 1 cleanly.
            if (serverWantsClose(buf, hdrEnd)) {
              done(pass1Ms);
              return;
            }

            // Start Pass 2 on the warmed keep-alive TLS socket after v2rayN's 100ms spacing.
            buf.clear();
            pass = 1;
            writeOffset = 0;
            void firePass2() {
              if (completer.isCompleted) return;
              armPassTimer();
              pass2Sw.start();
              pumpWrite();
            }
            if (interPassDelay > Duration.zero) {
              passTimer?.cancel();
              passTimer = Timer(interPassDelay, firePass2);
            } else {
              firePass2();
            }
          } else {
            // Pass 2: stop timer as soon as HTTP response headers arrive (ResponseHeadersRead)!
            pass2Sw.stop();
            final ms2 = pass2Sw.elapsedMilliseconds.clamp(1, 9999);
            final best = (pass1Ms != null && pass1Ms! < ms2) ? pass1Ms! : ms2;
            done(best);
          }
          return;
        }
        if (event == RawSocketEvent.readClosed || event == RawSocketEvent.closed) {
          done(pass1Ms);
        }
      },
      onError: (_) => done(pass1Ms),
      onDone: () => done(pass1Ms),
    );

    armPassTimer();
    pumpWrite();
    return completer.future;
  }


  static Future<HttpsBytesReply> _fetchDirectHttpClient(
    String host,
    String path, {
    Map<String, String> headers = const {},
    required Duration timeout,
  }) async {
    final client = HttpClient()
      ..connectionTimeout = timeout
      ..autoUncompress = true
      ..findProxy = (_) => 'DIRECT';
    try {
      final cleanPath = path.startsWith('/') ? path : '/$path';
      final uri = Uri.parse('https://$host$cleanPath');
      final req = await client.getUrl(uri).timeout(timeout);
      req.followRedirects = true;
      req.maxRedirects = 3;
      req.headers.set(HttpHeaders.acceptHeader, '*/*');
      headers.forEach((k, v) => req.headers.set(k, v));

      final res = await req.close().timeout(timeout);
      final builder = BytesBuilder(copy: false);
      await for (final chunk in res.timeout(timeout)) {
        builder.add(chunk);
        if (builder.length > _maxBody) {
          throw const FormatException('the response is too large');
        }
      }

      final outHeaders = <String, String>{};
      res.headers.forEach((name, values) {
        if (values.isNotEmpty) outHeaders[name.toLowerCase()] = values.join(', ');
      });
      return HttpsBytesReply(res.statusCode, outHeaders, builder.takeBytes());
    } finally {
      client.close(force: true);
    }
  }

  /// TLS-over-SOCKS5 HTTPS GET using [RawSocket] -> [RawSecureSocket.secure] with
  /// subscription hand-off so the single-subscription socket stream is never closed
  /// or double-listened.
  static Future<HttpsBytesReply> _fetchViaSocks(
    String host,
    String path, {
    required int socksPort,
    Map<String, String> headers = const {},
    required Duration timeout,
  }) async {
    RawSocket? raw;
    RawSecureSocket? tls;
    _RawSocketReader? proxyReader;
    Timer? watchdog;

    void kill() {
      try {
        tls?.close();
      } catch (_) {}
      try {
        raw?.close();
      } catch (_) {}
    }

    try {
      raw = await RawSocket.connect(
        InternetAddress.loopbackIPv4,
        socksPort,
        timeout: const Duration(seconds: 4),
      );
      watchdog = Timer(timeout, kill);

      proxyReader = _RawSocketReader(raw);
      await _socksConnectRaw(raw, proxyReader, host, 443).timeout(timeout);

      // Hand off the existing RawSocket subscription directly to RawSecureSocket.secure
      final sub = proxyReader.detachSubscription();
      proxyReader = null;

      tls = await RawSecureSocket.secure(
        raw,
        subscription: sub,
        host: host,
        supportedProtocols: const ['http/1.1'],
      ).timeout(timeout);

      final cleanPath = path.startsWith('/') ? path : '/$path';
      final head = StringBuffer()
        ..write('GET $cleanPath HTTP/1.1\r\n')
        ..write('Host: $host\r\n')
        ..write('Accept: */*\r\n')
        ..write('Accept-Encoding: identity\r\n')
        ..write('Connection: close\r\n');
      headers.forEach((k, v) => head.write('$k: $v\r\n'));
      head.write('\r\n');

      final reqBytes = utf8.encode(head.toString());
      final bytes = await _exchangeHttpOverRawSecure(tls, reqBytes, limit: _maxBody).timeout(timeout);
      return parseBytes(Uint8List.fromList(bytes));
    } finally {
      watchdog?.cancel();
      await proxyReader?.cancel();
      kill();
    }
  }

  static Future<void> _writeAllRaw(RawSocket socket, List<int> data) async {
    var offset = 0;
    while (offset < data.length) {
      final written = socket.write(data, offset, data.length - offset);
      if (written > 0) {
        offset += written;
      } else {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
    }
  }

  static Future<void> _socksConnectRaw(
    RawSocket socket,
    _RawSocketReader reader,
    String host,
    int port,
  ) async {
    await _writeAllRaw(socket, const [5, 1, 0]);
    final hello = await reader.take(2);
    if (hello[0] != 5 || hello[1] != 0) {
      throw const SocketException('SOCKS5 refused the greeting');
    }

    final name = ascii.encode(host);
    final request = <int>[5, 1, 0, 3, name.length, ...name, (port >> 8) & 0xff, port & 0xff];
    await _writeAllRaw(socket, request);

    final reply = await reader.take(4);
    if (reply[0] != 5 || reply[1] != 0) {
      throw SocketException('SOCKS5 CONNECT failed (${reply[1]})');
    }
    switch (reply[3]) {
      case 1:
        await reader.take(6);
      case 4:
        await reader.take(18);
      case 3:
        final len = (await reader.take(1))[0];
        await reader.take(len + 2);
      default:
        throw const SocketException('SOCKS5 sent an unknown address type');
    }
  }

  static Future<List<int>> _exchangeHttpOverRawSecure(
    RawSecureSocket tls,
    List<int> reqBytes, {
    required int limit,
  }) {
    final completer = Completer<List<int>>();
    final buf = <int>[];
    var writeOffset = 0;
    int? headerEnd;
    int? contentLength;
    var isChunked = false;
    late StreamSubscription<RawSocketEvent> sub;

    void finish() {
      if (completer.isCompleted) return;
      sub.cancel();
      completer.complete(buf);
    }

    void fail(Object err) {
      if (completer.isCompleted) return;
      sub.cancel();
      completer.completeError(err);
    }

    void pumpWrite() {
      while (writeOffset < reqBytes.length) {
        final n = tls.write(reqBytes, writeOffset, reqBytes.length - writeOffset);
        if (n <= 0) {
          tls.writeEventsEnabled = true;
          return;
        }
        writeOffset += n;
      }
      tls.writeEventsEnabled = false;
    }

    bool hasChunkedTerminator(int bodyStart) {
      final len = buf.length;
      if (len < bodyStart + 5) return false;
      return buf[len - 5] == 48 &&
          buf[len - 4] == 13 &&
          buf[len - 3] == 10 &&
          buf[len - 2] == 13 &&
          buf[len - 1] == 10;
    }

    sub = tls.listen(
      (event) {
        if (event == RawSocketEvent.write) {
          pumpWrite();
        } else if (event == RawSocketEvent.read) {
          while (true) {
            final chunk = tls.read();
            if (chunk == null || chunk.isEmpty) break;
            buf.addAll(chunk);
            if (buf.length > limit) {
              fail(const FormatException('the response is too large'));
              return;
            }
          }
          if (headerEnd == null && buf.length >= 4) {
            final idx = _indexOfCrlfCrlf(buf);
            if (idx >= 0) {
              headerEnd = idx;
              final head = latin1.decode(buf.sublist(0, idx)).toLowerCase();
              for (final line in head.split('\r\n')) {
                if (line.startsWith('content-length:')) {
                  contentLength = int.tryParse(line.substring(15).trim());
                } else if (line.startsWith('transfer-encoding:') && line.contains('chunked')) {
                  isChunked = true;
                }
              }
              // HTTP 204 / 304 responses have no body
              final firstLine = head.split('\r\n').first;
              if (firstLine.contains(' 204') || firstLine.contains(' 304')) {
                contentLength ??= 0;
              }
            }
          }
          if (headerEnd != null) {
            final bodyLen = buf.length - (headerEnd! + 4);
            if (contentLength != null && bodyLen >= contentLength!) {
              finish();
            } else if (isChunked && hasChunkedTerminator(headerEnd! + 4)) {
              finish();
            }
          }
        } else if (event == RawSocketEvent.readClosed || event == RawSocketEvent.closed) {
          finish();
        }
      },
      onError: (Object err) => fail(err),
      onDone: finish,
      cancelOnError: true,
    );

    pumpWrite();
    return completer.future;
  }

  /// Splits a raw HTTP/1.x response into status, headers and binary body bytes.
  static HttpsBytesReply parseBytes(Uint8List raw) {
    final split = _indexOfCrlfCrlf(raw);
    if (split < 0) throw const FormatException('the response has no header boundary');
    final headText = latin1.decode(raw.sublist(0, split));
    final firstEnd = headText.indexOf('\r\n');
    final statusLine = firstEnd < 0 ? headText : headText.substring(0, firstEnd);
    final status = RegExp(r'^HTTP/1\.[01] (\d{3})(?:\s|$)').firstMatch(statusLine);
    if (status == null) throw const FormatException('the response has no status line');
    final headers = <String, String>{};
    if (firstEnd >= 0) {
      for (final line in headText.substring(firstEnd + 2).split('\r\n')) {
        final colon = line.indexOf(':');
        if (colon <= 0) continue;
        headers[line.substring(0, colon).trim().toLowerCase()] = line.substring(colon + 1).trim();
      }
    }
    var body = Uint8List.sublistView(raw, split + 4);
    if ((headers['transfer-encoding'] ?? '').toLowerCase().contains('chunked')) {
      body = unchunkBytes(body);
    }
    return HttpsBytesReply(int.parse(status.group(1)!), headers, body);
  }

  /// Splits a raw HTTP/1.x response. Public so the parser can be tested on its own.
  static HttpsReply parse(String response) {
    final split = response.indexOf('\r\n\r\n');
    if (split < 0) throw const FormatException('the response has no header boundary');
    final firstEnd = response.indexOf('\r\n');
    final status = RegExp(r'^HTTP/1\.[01] (\d{3})(?:\s|$)').firstMatch(response.substring(0, firstEnd));
    if (status == null) throw const FormatException('the response has no status line');
    final headers = <String, String>{};
    for (final line in response.substring(firstEnd + 2, split).split('\r\n')) {
      final colon = line.indexOf(':');
      if (colon <= 0) continue;
      headers[line.substring(0, colon).trim().toLowerCase()] = line.substring(colon + 1).trim();
    }
    var body = response.substring(split + 4);
    if ((headers['transfer-encoding'] ?? '').toLowerCase().contains('chunked')) body = unchunk(body);
    return HttpsReply(int.parse(status.group(1)!), headers, body);
  }

  static String unchunk(String body) {
    final out = StringBuffer();
    var offset = 0;
    while (offset < body.length) {
      final end = body.indexOf('\r\n', offset);
      if (end < 0) throw const FormatException('malformed chunk header');
      final size = int.tryParse(body.substring(offset, end).split(';').first.trim(), radix: 16);
      if (size == null || size < 0) throw const FormatException('malformed chunk size');
      if (size == 0) return out.toString();
      final from = end + 2;
      final to = from + size;
      if (to > body.length) throw const FormatException('truncated chunk');
      out.write(body.substring(from, to));
      offset = to + 2;
    }
    return out.toString();
  }

  static Uint8List unchunkBytes(Uint8List body) {
    final out = BytesBuilder(copy: false);
    var offset = 0;
    while (offset < body.length) {
      final end = _indexOfCrlf(body, offset);
      if (end < 0) throw const FormatException('malformed chunk header');
      final sizeText = latin1.decode(body.sublist(offset, end)).split(';').first.trim();
      final size = int.tryParse(sizeText, radix: 16);
      if (size == null || size < 0) throw const FormatException('malformed chunk size');
      if (size == 0) return out.takeBytes();
      final from = end + 2;
      final to = from + size;
      if (to > body.length) throw const FormatException('truncated chunk');
      out.add(Uint8List.sublistView(body, from, to));
      offset = to + 2;
    }
    return out.takeBytes();
  }

  static int _indexOfCrlfCrlf(List<int> data) {
    for (var i = 0; i <= data.length - 4; i++) {
      if (data[i] == 13 && data[i + 1] == 10 && data[i + 2] == 13 && data[i + 3] == 10) {
        return i;
      }
    }
    return -1;
  }

  static int _indexOfCrlf(Uint8List data, int start) {
    for (var i = start; i <= data.length - 2; i++) {
      if (data[i] == 13 && data[i + 1] == 10) return i;
    }
    return -1;
  }
}

class _RawSocketReader {
  _RawSocketReader(this._socket) {
    _sub = _socket.listen(
      (event) {
        if (event == RawSocketEvent.read) {
          while (true) {
            final data = _socket.read();
            if (data == null || data.isEmpty) break;
            _buf.addAll(data);
          }
          _wake();
        } else if (event == RawSocketEvent.readClosed || event == RawSocketEvent.closed) {
          _done = true;
          _wake();
        }
      },
      onError: (Object _) {
        _done = true;
        _wake();
      },
      onDone: () {
        _done = true;
        _wake();
      },
      cancelOnError: true,
    );
  }

  final RawSocket _socket;
  late final StreamSubscription<RawSocketEvent> _sub;
  final List<int> _buf = <int>[];
  bool _done = false;
  bool _detached = false;
  int _want = 0;
  Completer<void>? _waiter;

  void _wake() {
    final w = _waiter;
    if (w != null && (_done || _buf.length >= _want)) {
      _waiter = null;
      w.complete();
    }
  }

  Future<List<int>> take(int n) async {
    while (_buf.length < n && !_done) {
      _want = n;
      final w = Completer<void>();
      _waiter = w;
      await w.future;
    }
    if (_buf.length < n) throw const SocketException('the connection closed early');
    final out = _buf.sublist(0, n);
    _buf.removeRange(0, n);
    return out;
  }

  StreamSubscription<RawSocketEvent> detachSubscription() {
    _detached = true;
    return _sub;
  }

  Future<void> cancel() async {
    if (_detached) return;
    await _sub.cancel();
  }
}
