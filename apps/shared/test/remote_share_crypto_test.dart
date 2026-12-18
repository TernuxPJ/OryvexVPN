import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:oryvex_shared/src/core/remote_share_crypto.dart';

Uint8List _hexToBytes(String hex) {
  final clean = hex.replaceAll(RegExp(r'\s+'), '');
  final out = Uint8List(clean.length ~/ 2);
  for (var i = 0; i < out.length; i++) {
    out[i] = int.parse(clean.substring(i * 2, i * 2 + 2), radix: 16);
  }
  return out;
}

String _bytesToHex(Uint8List bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

void main() {
  group('RemoteShareCrypto AES-256-GCM & Invite Code', () {
    test('matches NIST SP 800-38D AES-256-GCM test vector (Test Case 13)', () {
      // NIST SP 800-38D Test Case 13: 256-bit zero key, 96-bit zero IV, empty PT & AAD
      final key = Uint8List(32);
      final iv = Uint8List(12);
      final sealed = RemoteShareCrypto.aes256GcmEncrypt(
        key: key,
        nonce: iv,
        plaintext: Uint8List(0),
        aad: Uint8List(0),
      );
      expect(_bytesToHex(sealed), '530f8afbc74536b9a963b4f1c4cb738b');

      final opened = RemoteShareCrypto.aes256GcmDecrypt(
        key: key,
        nonce: iv,
        ciphertextWithTag: sealed,
        aad: Uint8List(0),
      );
      expect(opened, isEmpty);
    });

    test('matches NIST SP 800-38D AES-256-GCM test vector (Test Case 14)', () {
      // 256-bit zero key, 96-bit zero IV, 16 zero bytes PT, empty AAD
      final key = Uint8List(32);
      final iv = Uint8List(12);
      final pt = Uint8List(16);
      final sealed = RemoteShareCrypto.aes256GcmEncrypt(
        key: key,
        nonce: iv,
        plaintext: pt,
        aad: Uint8List(0),
      );
      expect(
        _bytesToHex(sealed),
        'cea7403d4d606b6e074ec5d3baf39d18d0d1c8a799996bf0265b98b5d48ab919',
      );

      final opened = RemoteShareCrypto.aes256GcmDecrypt(
        key: key,
        nonce: iv,
        ciphertextWithTag: sealed,
        aad: Uint8List(0),
      );
      expect(opened, pt);
    });

    test('encodes and decodes RS- Base58 invite code round-trip in memory', () {
      final uuid = RemoteShareCrypto.generateUuidV4();
      final path = RemoteShareCrypto.generateRandomPath();
      final payload = RemoteShareInvitePayload(
        subdomain: 'bright-river-4291',
        uuid: uuid,
        path: path,
      );

      final code = RemoteShareCrypto.encodeInvite(payload);
      expect(code.startsWith('RS-'), isTrue);
      // Must not leak plaintext subdomain or UUID inside the encoded string
      expect(code.contains('bright-river'), isFalse);
      expect(code.contains(uuid), isFalse);

      final decoded = RemoteShareCrypto.decodeInvite(code);
      expect(decoded.subdomain, 'bright-river-4291');
      expect(decoded.fullHost, 'bright-river-4291.trycloudflare.com');
      expect(decoded.uuid, uuid);
      expect(decoded.path, path);

      // Ensure toString() never leaks sensitive tunnel details into logs
      final safeStr = decoded.toString();
      expect(safeStr.contains('bright-river'), isFalse);
      expect(safeStr.contains(uuid), isFalse);
    });

    test('rejects tampered invite codes via GCM auth tag', () {
      final payload = RemoteShareInvitePayload(
        subdomain: 'calm-cloud-8812',
        uuid: RemoteShareCrypto.generateUuidV4(),
        path: '/ws8812abcd',
      );
      final code = RemoteShareCrypto.encodeInvite(payload);
      final chars = code.split('');
      final lastIdx = chars.length - 1;
      chars[lastIdx] = chars[lastIdx] == '1' ? '2' : '1';
      final tampered = chars.join();

      expect(
        () => RemoteShareCrypto.decodeInvite(tampered),
        throwsA(isA<FormatException>()),
      );
    });

    test('supports Base64URL encoding and round-trip decoding', () {
      final uuid = RemoteShareCrypto.generateUuidV4();
      final code = RemoteShareCrypto.encodeInvite(
        RemoteShareInvitePayload(
          subdomain: 'https://silver-pine-1234.trycloudflare.com',
          uuid: uuid,
          path: '/rs99',
        ),
        useBase64Url: true,
      );
      expect(code.startsWith('RS-'), isTrue);
      final decoded = RemoteShareCrypto.decodeInvite(code);
      expect(decoded.subdomain, 'silver-pine-1234');
      expect(decoded.uuid, uuid);
      expect(decoded.path, '/rs99');
    });

    test('rejects wrong decryption key', () {
      final keyA = _hexToBytes('000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f');
      final keyB = _hexToBytes('ff0102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f');
      final nonce = Uint8List.fromList(utf8.encode('123456789012'));
      final sealed = RemoteShareCrypto.aes256GcmEncrypt(
        key: keyA,
        nonce: nonce,
        plaintext: Uint8List.fromList(utf8.encode('secret-tunnel')),
      );
      expect(
        () => RemoteShareCrypto.aes256GcmDecrypt(
          key: keyB,
          nonce: nonce,
          ciphertextWithTag: sealed,
        ),
        throwsA(isA<FormatException>()),
      );
    });
  });
}
