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
/// `DIRECT` proxy bypass) and tunnelled connections through the core's local SOCKS5 port.
class HttpsGet {
  HttpsGet._();

  static const _maxBody = 4 * 1024 * 1024;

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

  /// Native Dart [HttpClient] direct HTTPS request (bypasses stale OS proxy, handles IPv4/IPv6,
  /// redirects, gzip/deflate, and Content-Length without ever hanging for TCP EOF).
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

  /// Manual TLS-over-SOCKS5 HTTPS GET with early completion on Content-Length / chunk end
  /// so Cloudflare keep-alive connections never hang waiting for TCP EOF.
  static Future<HttpsBytesReply> _fetchViaSocks(
    String host,
    String path, {
    required int socksPort,
    Map<String, String> headers = const {},
    required Duration timeout,
  }) async {
    Socket? raw;
    SecureSocket? tls;
    _Reader? proxyReader;
    Timer? watchdog;
    void kill() {
      tls?.destroy();
      raw?.destroy();
    }

    try {
      raw = await Socket.connect(InternetAddress.loopbackIPv4, socksPort, timeout: const Duration(seconds: 4));
      watchdog = Timer(timeout, kill);
      proxyReader = _Reader(raw);
      await _socksConnect(raw, proxyReader, host, 443).timeout(const Duration(seconds: 8));
      await proxyReader.cancel();
      proxyReader = null;
      tls = await SecureSocket.secure(raw, host: host, supportedProtocols: const ['http/1.1']).timeout(timeout);

      final head = StringBuffer()
        ..write('GET $path HTTP/1.1\r\n')
        ..write('Host: $host\r\n')
        ..write('Accept: */*\r\n')
        ..write('Accept-Encoding: identity\r\n')
        ..write('Connection: close\r\n');
      headers.forEach((k, v) => head.write('$k: $v\r\n'));
      head.write('\r\n');
      tls.write(head.toString());
      await tls.flush();

      final reader = _Reader(tls);
      late final List<int> bytes;
      try {
        bytes = await reader.readHttpResponse(limit: _maxBody).timeout(timeout);
      } finally {
        await reader.cancel();
      }
      return parseBytes(Uint8List.fromList(bytes));
    } finally {
      watchdog?.cancel();
      await proxyReader?.cancel();
      kill();
    }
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

  static Future<void> _socksConnect(Socket socket, _Reader reader, String host, int port) async {
    socket.add(const [5, 1, 0]);
    await socket.flush();
    final hello = await reader.take(2);
    if (hello[0] != 5 || hello[1] != 0) throw const SocketException('SOCKS5 refused the greeting');

    final name = ascii.encode(host);
    final request = <int>[5, 1, 0, 3, name.length, ...name, (port >> 8) & 0xff, port & 0xff];
    socket.add(request);
    await socket.flush();

    final reply = await reader.take(4);
    if (reply[0] != 5 || reply[1] != 0) throw SocketException('SOCKS5 CONNECT failed (${reply[1]})');
    switch (reply[3]) {
      case 1:
        await reader.take(6);
      case 4:
        await reader.take(18);
      case 3:
        await reader.take((await reader.take(1))[0] + 2);
      default:
        throw const SocketException('SOCKS5 sent an unknown address type');
    }
  }
}

class _Reader {
  _Reader(Socket socket) {
    _sub = socket.listen(
      (data) {
        _buf.addAll(data);
        _wake();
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

  late final StreamSubscription<List<int>> _sub;
  final List<int> _buf = <int>[];
  bool _done = false;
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

  /// Reads an HTTP/1.x response and returns immediately once Content-Length bytes
  /// or the terminal chunk (`0\r\n\r\n`) arrive — without waiting for TCP EOF.
  Future<List<int>> readHttpResponse({required int limit}) async {
    int? headerEnd;
    int? contentLength;
    var isChunked = false;

    while (!_done && _buf.length <= limit) {
      if (headerEnd == null && _buf.length >= 4) {
        final idx = HttpsGet._indexOfCrlfCrlf(_buf);
        if (idx >= 0) {
          headerEnd = idx;
          final head = latin1.decode(_buf.sublist(0, idx)).toLowerCase();
          for (final line in head.split('\r\n')) {
            if (line.startsWith('content-length:')) {
              contentLength = int.tryParse(line.substring(15).trim());
            } else if (line.startsWith('transfer-encoding:') && line.contains('chunked')) {
              isChunked = true;
            }
          }
        }
      }

      if (headerEnd != null) {
        final bodyLen = _buf.length - (headerEnd + 4);
        if (contentLength != null && bodyLen >= contentLength) {
          break;
        }
        if (isChunked && _hasChunkedTerminator(headerEnd + 4)) {
          break;
        }
      }

      _want = _buf.length + 1;
      final w = Completer<void>();
      _waiter = w;
      await w.future;
    }

    if (_buf.length > limit) throw const FormatException('the response is too large');
    final out = List<int>.of(_buf);
    _buf.clear();
    return out;
  }

  bool _hasChunkedTerminator(int bodyStart) {
    final len = _buf.length;
    if (len < bodyStart + 5) return false;
    // Check for `0\r\n\r\n` at the end of the buffer.
    return _buf[len - 5] == 48 &&
        _buf[len - 4] == 13 &&
        _buf[len - 3] == 10 &&
        _buf[len - 2] == 13 &&
        _buf[len - 1] == 10;
  }

  Future<void> cancel() => _sub.cancel();
}
