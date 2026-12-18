import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

/// In-memory-only decoded Remote Share invitation payload.
///
/// The raw TryCloudflare subdomain and UUID are intentionally redacted from
/// [toString] so they are never accidentally leaked into logs, crash reports,
/// or UI widgets.
class RemoteShareInvitePayload {
  const RemoteShareInvitePayload({
    required this.subdomain,
    required this.uuid,
    required this.path,
  });

  /// First DNS label of `<subdomain>.trycloudflare.com` (without suffix).
  final String subdomain;

  /// Canonical RFC 4122 UUID v4 string (`xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx`).
  final String uuid;

  /// Random WebSocket path (e.g. `/rs-a1b2c3d4`).
  final String path;

  /// Full TryCloudflare hostname reconstructed only in RAM when building Xray config.
  String get fullHost => '$subdomain.trycloudflare.com';

  @override
  String toString() => 'RemoteShareInvitePayload(subdomain: <redacted>, uuid: <redacted>, pathLen: ${path.length})';
}

/// Offline, serverless invite code codec using pure-Dart NIST SP 800-38D
/// **AES-256-GCM** + **Base58** with the `RS-` prefix.
///
/// Wire format (plaintext before AES-256-GCM):
///   `[0]        ` version (`0x01`)
///   `[1]        ` subdomain length `L_s` (1..63)
///   `[2..2+L_s) ` subdomain UTF-8 bytes (no `.trycloudflare.com`)
///   `[+0..+16)  ` raw 16-byte UUID
///   `[+16]      ` path length `L_p` (1..64)
///   `[+17..end) ` path UTF-8 bytes
///
/// Ciphertext envelope before Base58:
///   `[0..12)    ` 12-byte CSPRNG Nonce
///   `[12..n-16) ` AES-256-GCM ciphertext
///   `[n-16..n)  ` 16-byte GCM authentication tag
class RemoteShareCrypto {
  RemoteShareCrypto._();

  static const String codePrefix = 'RS-';
  static const int _version = 1;
  static const int _nonceLen = 12;
  static const int _tagLen = 16;

  /// Internal 256-bit application key (32 bytes) for offline invite sealing.
  static final Uint8List _defaultKey = Uint8List.fromList(const <int>[
    0x4f, 0x72, 0x79, 0x76, 0x65, 0x78, 0x52, 0x65,
    0x6d, 0x6f, 0x74, 0x65, 0x53, 0x68, 0x61, 0x72,
    0x65, 0x2d, 0x41, 0x45, 0x53, 0x32, 0x35, 0x36,
    0x47, 0x43, 0x4d, 0x2d, 0x76, 0x31, 0x21, 0x9a,
  ]);

  static final Uint8List _aad = Uint8List.fromList(utf8.encode('oryvex-rs-v1'));

  static const String _base58Alphabet =
      '123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz';

  /// Generates a cryptographically secure random UUID v4 string.
  static String generateUuidV4([Random? rng]) {
    final r = rng ?? Random.secure();
    final bytes = Uint8List(16);
    for (var i = 0; i < 16; i++) {
      bytes[i] = r.nextInt(256);
    }
    bytes[6] = (bytes[6] & 0x0f) | 0x40; // version 4
    bytes[8] = (bytes[8] & 0x3f) | 0x80; // RFC 4122 variant
    return formatUuidBytes(bytes);
  }

  /// Generates a random WebSocket path (e.g. `/ws9a7f3c1e2b`).
  static String generateRandomPath({int length = 10, Random? rng}) {
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    final r = rng ?? Random.secure();
    final buf = StringBuffer('/');
    for (var i = 0; i < length; i++) {
      buf.write(chars[r.nextInt(chars.length)]);
    }
    return buf.toString();
  }

  /// Encodes a [RemoteShareInvitePayload] into a compact encrypted `RS-...` code.
  static String encodeInvite(
    RemoteShareInvitePayload payload, {
    Uint8List? keyOverride,
    Uint8List? nonceOverride,
    bool useBase64Url = false,
  }) {
    final sub = _normalizeSubdomain(payload.subdomain);
    final subBytes = utf8.encode(sub);
    if (subBytes.isEmpty || subBytes.length > 63) {
      throw const FormatException('Invalid TryCloudflare subdomain length.');
    }
    final uuidBytes = parseUuidBytes(payload.uuid);
    final cleanPath = payload.path.startsWith('/') ? payload.path : '/${payload.path}';
    final pathBytes = utf8.encode(cleanPath);
    if (pathBytes.isEmpty || pathBytes.length > 64) {
      throw const FormatException('Invalid WebSocket path length.');
    }

    final plain = Uint8List(1 + 1 + subBytes.length + 16 + 1 + pathBytes.length);
    var off = 0;
    plain[off++] = _version;
    plain[off++] = subBytes.length;
    plain.setRange(off, off + subBytes.length, subBytes);
    off += subBytes.length;
    plain.setRange(off, off + 16, uuidBytes);
    off += 16;
    plain[off++] = pathBytes.length;
    plain.setRange(off, off + pathBytes.length, pathBytes);

    final key = keyOverride ?? _defaultKey;
    final nonce = nonceOverride ?? _randomBytes(_nonceLen);
    if (nonce.length != _nonceLen) {
      throw ArgumentError('AES-GCM nonce must be 12 bytes.');
    }

    final sealed = _Aes256Gcm.encrypt(
      key: key,
      nonce: nonce,
      plaintext: plain,
      aad: _aad,
    );

    final envelope = Uint8List(_nonceLen + sealed.length);
    envelope.setRange(0, _nonceLen, nonce);
    envelope.setRange(_nonceLen, envelope.length, sealed);

    final encoded = useBase64Url
        ? base64UrlEncode(envelope).replaceAll('=', '')
        : base58Encode(envelope);
    return '$codePrefix$encoded';
  }

  /// Decodes and authenticates an `RS-...` invite code strictly in memory.
  /// Throws [FormatException] if the code is malformed or tampered with.
  static RemoteShareInvitePayload decodeInvite(
    String rawCode, {
    Uint8List? keyOverride,
  }) {
    final trimmed = rawCode.trim();
    if (!trimmed.startsWith(codePrefix)) {
      throw const FormatException('Invite code must start with RS-.');
    }
    final body = trimmed.substring(codePrefix.length).trim();
    if (body.isEmpty) {
      throw const FormatException('Invite code body is empty.');
    }

    Uint8List envelope;
    try {
      envelope = base58Decode(body);
    } catch (_) {
      // Optional Base64URL compatibility fallback
      final padded = body.padRight(body.length + ((4 - body.length % 4) % 4), '=');
      envelope = Uint8List.fromList(base64Url.decode(padded));
    }

    if (envelope.length < _nonceLen + _tagLen + 20) {
      throw const FormatException('Invite code is truncated or invalid.');
    }

    final nonce = envelope.sublist(0, _nonceLen);
    final cipherAndTag = envelope.sublist(_nonceLen);
    final key = keyOverride ?? _defaultKey;

    final plain = _Aes256Gcm.decrypt(
      key: key,
      nonce: nonce,
      ciphertextWithTag: cipherAndTag,
      aad: _aad,
    );

    if (plain.length < 20 || plain[0] != _version) {
      throw const FormatException('Unsupported Remote Share invite version.');
    }

    var off = 1;
    final subLen = plain[off++];
    if (subLen <= 0 || off + subLen + 17 > plain.length) {
      throw const FormatException('Corrupted subdomain field.');
    }
    final subdomain = utf8.decode(plain.sublist(off, off + subLen));
    off += subLen;

    final uuid = formatUuidBytes(plain.sublist(off, off + 16));
    off += 16;

    final pathLen = plain[off++];
    if (pathLen <= 0 || off + pathLen != plain.length) {
      throw const FormatException('Corrupted path field.');
    }
    final path = utf8.decode(plain.sublist(off, off + pathLen));

    return RemoteShareInvitePayload(
      subdomain: subdomain,
      uuid: uuid,
      path: path,
    );
  }

  /// Extracts the first subdomain label from either a full TryCloudflare URL or bare label.
  static String _normalizeSubdomain(String input) {
    var s = input.trim().toLowerCase();
    s = s.replaceFirst(RegExp(r'^https?://'), '');
    final slash = s.indexOf('/');
    if (slash >= 0) s = s.substring(0, slash);
    if (s.endsWith('.trycloudflare.com')) {
      s = s.substring(0, s.length - '.trycloudflare.com'.length);
    }
    return s;
  }

  /// Parses a UUID string into 16 raw bytes.
  static Uint8List parseUuidBytes(String uuid) {
    final hex = uuid.replaceAll('-', '').trim();
    if (hex.length != 32 || !RegExp(r'^[0-9a-fA-F]{32}$').hasMatch(hex)) {
      throw FormatException('Invalid UUID: $uuid');
    }
    final out = Uint8List(16);
    for (var i = 0; i < 16; i++) {
      out[i] = int.parse(hex.substring(i * 2, i * 2 + 2), radix: 16);
    }
    return out;
  }

  /// Formats 16 raw bytes as a canonical UUID string.
  static String formatUuidBytes(Uint8List bytes) {
    if (bytes.length != 16) {
      throw ArgumentError('UUID requires exactly 16 bytes.');
    }
    final hex = StringBuffer();
    for (var i = 0; i < 16; i++) {
      if (i == 4 || i == 6 || i == 8 || i == 10) hex.write('-');
      hex.write(bytes[i].toRadixString(16).padLeft(2, '0'));
    }
    return hex.toString();
  }

  static Uint8List _randomBytes(int count) {
    final r = Random.secure();
    final out = Uint8List(count);
    for (var i = 0; i < count; i++) {
      out[i] = r.nextInt(256);
    }
    return out;
  }

  /// Encodes bytes using Bitcoin/IPFS Base58 alphabet.
  static String base58Encode(Uint8List input) {
    if (input.isEmpty) return '';
    var zeros = 0;
    while (zeros < input.length && input[zeros] == 0) {
      zeros++;
    }
    final copy = Uint8List.fromList(input);
    final encoded = <int>[];
    var startAt = zeros;
    while (startAt < copy.length) {
      var mod = 0;
      for (var i = startAt; i < copy.length; i++) {
        final num = (mod << 8) | copy[i];
        copy[i] = num ~/ 58;
        mod = num % 58;
      }
      encoded.add(_base58Alphabet.codeUnitAt(mod));
      while (startAt < copy.length && copy[startAt] == 0) {
        startAt++;
      }
    }
    for (var i = 0; i < zeros; i++) {
      encoded.add(_base58Alphabet.codeUnitAt(0));
    }
    return String.fromCharCodes(encoded.reversed);
  }

  /// Decodes Base58 text into raw bytes.
  static Uint8List base58Decode(String input) {
    if (input.isEmpty) return Uint8List(0);
    final input58 = Uint8List(input.length);
    for (var i = 0; i < input.length; i++) {
      final idx = _base58Alphabet.indexOf(input[i]);
      if (idx < 0) {
        throw FormatException('Invalid Base58 character at index $i.');
      }
      input58[i] = idx;
    }
    var zeros = 0;
    while (zeros < input58.length && input58[zeros] == 0) {
      zeros++;
    }
    final temp = Uint8List(input.length);
    var j = temp.length;
    var startAt = zeros;
    while (startAt < input58.length) {
      var mod = 0;
      for (var i = startAt; i < input58.length; i++) {
        final num = mod * 58 + input58[i];
        input58[i] = num ~/ 256;
        mod = num % 256;
      }
      temp[--j] = mod;
      while (startAt < input58.length && input58[startAt] == 0) {
        startAt++;
      }
    }
    while (j < temp.length && temp[j] == 0) {
      j++;
    }
    final out = Uint8List(zeros + (temp.length - j));
    out.setRange(zeros, out.length, temp, j);
    return out;
  }

  /// Direct AES-256-GCM exposure for NIST vector unit testing.
  static Uint8List aes256GcmEncrypt({
    required Uint8List key,
    required Uint8List nonce,
    required Uint8List plaintext,
    Uint8List? aad,
  }) =>
      _Aes256Gcm.encrypt(
        key: key,
        nonce: nonce,
        plaintext: plaintext,
        aad: aad ?? Uint8List(0),
      );

  /// Direct AES-256-GCM decryption for NIST vector unit testing.
  static Uint8List aes256GcmDecrypt({
    required Uint8List key,
    required Uint8List nonce,
    required Uint8List ciphertextWithTag,
    Uint8List? aad,
  }) =>
      _Aes256Gcm.decrypt(
        key: key,
        nonce: nonce,
        ciphertextWithTag: ciphertextWithTag,
        aad: aad ?? Uint8List(0),
      );
}

/// Pure-Dart RFC/NIST SP 800-38D AES-256-GCM implementation (zero external deps).
class _Aes256Gcm {
  _Aes256Gcm._();

  static const List<int> _sbox = <int>[
    0x63, 0x7c, 0x77, 0x7b, 0xf2, 0x6b, 0x6f, 0xc5, 0x30, 0x01, 0x67, 0x2b, 0xfe, 0xd7, 0xab, 0x76,
    0xca, 0x82, 0xc9, 0x7d, 0xfa, 0x59, 0x47, 0xf0, 0xad, 0xd4, 0xa2, 0xaf, 0x9c, 0xa4, 0x72, 0xc0,
    0xb7, 0xfd, 0x93, 0x26, 0x36, 0x3f, 0xf7, 0xcc, 0x34, 0xa5, 0xe5, 0xf1, 0x71, 0xd8, 0x31, 0x15,
    0x04, 0xc7, 0x23, 0xc3, 0x18, 0x96, 0x05, 0x9a, 0x07, 0x12, 0x80, 0xe2, 0xeb, 0x27, 0xb2, 0x75,
    0x09, 0x83, 0x2c, 0x1a, 0x1b, 0x6e, 0x5a, 0xa0, 0x52, 0x3b, 0xd6, 0xb3, 0x29, 0xe3, 0x2f, 0x84,
    0x53, 0xd1, 0x00, 0xed, 0x20, 0xfc, 0xb1, 0x5b, 0x6a, 0xcb, 0xbe, 0x39, 0x4a, 0x4c, 0x58, 0xcf,
    0xd0, 0xef, 0xaa, 0xfb, 0x43, 0x4d, 0x33, 0x85, 0x45, 0xf9, 0x02, 0x7f, 0x50, 0x3c, 0x9f, 0xa8,
    0x51, 0xa3, 0x40, 0x8f, 0x92, 0x9d, 0x38, 0xf5, 0xbc, 0xb6, 0xda, 0x21, 0x10, 0xff, 0xf3, 0xd2,
    0xcd, 0x0c, 0x13, 0xec, 0x5f, 0x97, 0x44, 0x17, 0xc4, 0xa7, 0x7e, 0x3d, 0x64, 0x5d, 0x19, 0x73,
    0x60, 0x81, 0x4f, 0xdc, 0x22, 0x2a, 0x90, 0x88, 0x46, 0xee, 0xb8, 0x14, 0xde, 0x5e, 0x0b, 0xdb,
    0xe0, 0x32, 0x3a, 0x0a, 0x49, 0x06, 0x24, 0x5c, 0xc2, 0xd3, 0xac, 0x62, 0x91, 0x95, 0xe4, 0x79,
    0xe7, 0xc8, 0x37, 0x6d, 0x8d, 0xd5, 0x4e, 0xa9, 0x6c, 0x56, 0xf4, 0xea, 0x65, 0x7a, 0xae, 0x08,
    0xba, 0x78, 0x25, 0x2e, 0x1c, 0xa6, 0xb4, 0xc6, 0xe8, 0xdd, 0x74, 0x1f, 0x4b, 0xbd, 0x8b, 0x8a,
    0x70, 0x3e, 0xb5, 0x66, 0x48, 0x03, 0xf6, 0x0e, 0x61, 0x35, 0x57, 0xb9, 0x86, 0xc1, 0x1d, 0x9e,
    0xe1, 0xf8, 0x98, 0x11, 0x69, 0xd9, 0x8e, 0x94, 0x9b, 0x1e, 0x87, 0xe9, 0xce, 0x55, 0x28, 0xdf,
    0x8c, 0xa1, 0x89, 0x0d, 0xbf, 0xe6, 0x42, 0x68, 0x41, 0x99, 0x2d, 0x0f, 0xb0, 0x54, 0xbb, 0x16,
  ];

  static const List<int> _rcon = <int>[0x01, 0x02, 0x04, 0x08, 0x10, 0x20, 0x40];

  static Uint8List encrypt({
    required Uint8List key,
    required Uint8List nonce,
    required Uint8List plaintext,
    required Uint8List aad,
  }) {
    if (key.length != 32) throw ArgumentError('AES-256 requires a 32-byte key.');
    if (nonce.length != 12) throw ArgumentError('GCM requires a 12-byte nonce.');
    final rk = _expandKey256(key);
    final h = _aesEncryptBlock(Uint8List(16), rk);

    final j0 = Uint8List(16);
    j0.setRange(0, 12, nonce);
    j0[15] = 1;

    final ciphertext = _gctr(rk, _inc32(j0), plaintext);
    final s = _ghash(h, aad, ciphertext);
    final tag = _gctr(rk, j0, s);

    final out = Uint8List(ciphertext.length + 16);
    out.setRange(0, ciphertext.length, ciphertext);
    out.setRange(ciphertext.length, out.length, tag);
    return out;
  }

  static Uint8List decrypt({
    required Uint8List key,
    required Uint8List nonce,
    required Uint8List ciphertextWithTag,
    required Uint8List aad,
  }) {
    if (key.length != 32) throw ArgumentError('AES-256 requires a 32-byte key.');
    if (nonce.length != 12) throw ArgumentError('GCM requires a 12-byte nonce.');
    if (ciphertextWithTag.length < 16) {
      throw const FormatException('Ciphertext missing 16-byte authentication tag.');
    }

    final rk = _expandKey256(key);
    final h = _aesEncryptBlock(Uint8List(16), rk);

    final j0 = Uint8List(16);
    j0.setRange(0, 12, nonce);
    j0[15] = 1;

    final ctLen = ciphertextWithTag.length - 16;
    final ciphertext = ciphertextWithTag.sublist(0, ctLen);
    final providedTag = ciphertextWithTag.sublist(ctLen);

    final s = _ghash(h, aad, ciphertext);
    final expectedTag = _gctr(rk, j0, s);

    // Constant-time tag comparison
    var diff = 0;
    for (var i = 0; i < 16; i++) {
      diff |= providedTag[i] ^ expectedTag[i];
    }
    if (diff != 0) {
      throw const FormatException('AES-256-GCM authentication tag mismatch.');
    }

    return _gctr(rk, _inc32(j0), ciphertext);
  }

  static Uint8List _inc32(Uint8List block) {
    final out = Uint8List.fromList(block);
    final ctr = ((out[12] << 24) | (out[13] << 16) | (out[14] << 8) | out[15]) + 1;
    out[12] = (ctr >>> 24) & 0xff;
    out[13] = (ctr >>> 16) & 0xff;
    out[14] = (ctr >>> 8) & 0xff;
    out[15] = ctr & 0xff;
    return out;
  }

  static Uint8List _gctr(Uint8List rk, Uint8List icb, Uint8List input) {
    if (input.isEmpty) return Uint8List(0);
    final out = Uint8List(input.length);
    var cb = Uint8List.fromList(icb);
    for (var off = 0; off < input.length; off += 16) {
      final ks = _aesEncryptBlock(cb, rk);
      final take = (input.length - off) < 16 ? (input.length - off) : 16;
      for (var i = 0; i < take; i++) {
        out[off + i] = input[off + i] ^ ks[i];
      }
      cb = _inc32(cb);
    }
    return out;
  }

  static Uint8List _ghash(Uint8List h, Uint8List aad, Uint8List ct) {
    final y = Uint8List(16);
    void feed(Uint8List data) {
      for (var off = 0; off < data.length; off += 16) {
        final take = (data.length - off) < 16 ? (data.length - off) : 16;
        for (var i = 0; i < take; i++) {
          y[i] ^= data[off + i];
        }
        _gfMul(y, h);
      }
    }

    feed(aad);
    feed(ct);

    final lenBlock = Uint8List(16);
    final aadBits = aad.length * 8;
    final ctBits = ct.length * 8;
    _writeUint64BE(lenBlock, 0, aadBits);
    _writeUint64BE(lenBlock, 8, ctBits);
    for (var i = 0; i < 16; i++) {
      y[i] ^= lenBlock[i];
    }
    _gfMul(y, h);
    return y;
  }

  static void _writeUint64BE(Uint8List buf, int offset, int value) {
    final hi = (value ~/ 0x100000000) & 0xffffffff;
    final lo = value & 0xffffffff;
    buf[offset] = (hi >>> 24) & 0xff;
    buf[offset + 1] = (hi >>> 16) & 0xff;
    buf[offset + 2] = (hi >>> 8) & 0xff;
    buf[offset + 3] = hi & 0xff;
    buf[offset + 4] = (lo >>> 24) & 0xff;
    buf[offset + 5] = (lo >>> 16) & 0xff;
    buf[offset + 6] = (lo >>> 8) & 0xff;
    buf[offset + 7] = lo & 0xff;
  }

  /// Multiplication in GF(2^128) modulo x^128 + x^7 + x^2 + x + 1.
  static void _gfMul(Uint8List x, Uint8List y) {
    final z = Uint8List(16);
    final v = Uint8List.fromList(y);
    for (var i = 0; i < 128; i++) {
      final bit = (x[i >> 3] >> (7 - (i & 7))) & 1;
      if (bit == 1) {
        for (var j = 0; j < 16; j++) {
          z[j] ^= v[j];
        }
      }
      final lsb = v[15] & 1;
      for (var j = 15; j > 0; j--) {
        v[j] = ((v[j] >> 1) | ((v[j - 1] & 1) << 7)) & 0xff;
      }
      v[0] = (v[0] >> 1) & 0xff;
      if (lsb == 1) {
        v[0] ^= 0xe1;
      }
    }
    x.setAll(0, z);
  }

  /// AES-256 key schedule -> 15 round keys (240 bytes).
  static Uint8List _expandKey256(Uint8List key) {
    final rk = Uint8List(240);
    rk.setRange(0, 32, key);
    var bytesGenerated = 32;
    var rconIdx = 0;
    final temp = Uint8List(4);
    while (bytesGenerated < 240) {
      for (var i = 0; i < 4; i++) {
        temp[i] = rk[bytesGenerated - 4 + i];
      }
      if (bytesGenerated % 32 == 0) {
        final t = temp[0];
        temp[0] = _sbox[temp[1]] ^ _rcon[rconIdx++];
        temp[1] = _sbox[temp[2]];
        temp[2] = _sbox[temp[3]];
        temp[3] = _sbox[t];
      } else if (bytesGenerated % 32 == 16) {
        for (var i = 0; i < 4; i++) {
          temp[i] = _sbox[temp[i]];
        }
      }
      for (var i = 0; i < 4; i++) {
        rk[bytesGenerated] = rk[bytesGenerated - 32] ^ temp[i];
        bytesGenerated++;
      }
    }
    return rk;
  }

  static int _xtime(int a) => ((a << 1) ^ ((a & 0x80) != 0 ? 0x1b : 0x00)) & 0xff;

  static Uint8List _aesEncryptBlock(Uint8List input, Uint8List rk) {
    final s = Uint8List.fromList(input);
    for (var i = 0; i < 16; i++) {
      s[i] ^= rk[i];
    }
    for (var round = 1; round <= 14; round++) {
      // SubBytes
      for (var i = 0; i < 16; i++) {
        s[i] = _sbox[s[i]];
      }
      // ShiftRows
      var t = s[1];
      s[1] = s[5];
      s[5] = s[9];
      s[9] = s[13];
      s[13] = t;

      t = s[2];
      s[2] = s[10];
      s[10] = t;
      t = s[6];
      s[6] = s[14];
      s[14] = t;

      t = s[15];
      s[15] = s[11];
      s[11] = s[7];
      s[7] = s[3];
      s[3] = t;

      // MixColumns (skip on final round 14)
      if (round < 14) {
        for (var c = 0; c < 4; c++) {
          final i = c * 4;
          final a0 = s[i];
          final a1 = s[i + 1];
          final a2 = s[i + 2];
          final a3 = s[i + 3];
          final xr = a0 ^ a1 ^ a2 ^ a3;
          s[i] ^= xr ^ _xtime(a0 ^ a1);
          s[i + 1] ^= xr ^ _xtime(a1 ^ a2);
          s[i + 2] ^= xr ^ _xtime(a2 ^ a3);
          s[i + 3] ^= xr ^ _xtime(a3 ^ a0);
        }
      }

      // AddRoundKey
      final rkOff = round * 16;
      for (var i = 0; i < 16; i++) {
        s[i] ^= rk[rkOff + i];
      }
    }
    return s;
  }
}
