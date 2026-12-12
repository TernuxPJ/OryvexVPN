import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/controller.dart';
import '../../core/oryvex_relay_script.dart';
import '../theme.dart';
import 'ox_toast.dart';

/// Opens the dedicated **OryvexVPN Relay** setup & one-click Cloudflare Worker deployer.
/// Completely separate from Fox Relay — deploys a unified `oryvexvpn-relay` Worker
/// supporting Astral ECH/DoH, Towix, Fox, and Mirror fallback, then saves the live URL
/// directly into `settings.globalRelayUrl` and enables `settings.globalRelayEnabled`.
Future<void> showOryvexRelaySetup(
  BuildContext context, {
  required CoreController controller,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Ox.card,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) => _OryvexRelaySheet(controller: controller),
  );
}

class _OryvexRelaySheet extends StatefulWidget {
  const _OryvexRelaySheet({required this.controller});

  final CoreController controller;

  @override
  State<_OryvexRelaySheet> createState() => _OryvexRelaySheetState();
}

class _OryvexRelaySheetState extends State<_OryvexRelaySheet> {
  final _tokenCtrl = TextEditingController();
  final _workerNameCtrl = TextEditingController(text: 'oryvexvpn-relay');
  bool _deploying = false;
  bool _testing = false;
  String? _status;
  bool _statusIsError = false;

  @override
  void dispose() {
    _tokenCtrl.dispose();
    _workerNameCtrl.dispose();
    super.dispose();
  }

  String _randomSecret([int len = 40]) {
    const chars = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    final rng = Random.secure();
    return List.generate(len, (_) => chars[rng.nextInt(chars.length)]).join();
  }

  Future<Map<String, dynamic>> _cfJson(
    HttpClient client,
    String method,
    String path,
    String token, {
    String? body,
    String contentType = 'application/json',
  }) async {
    final uri = Uri.parse('https://api.cloudflare.com/client/v4$path');
    final req = await client.openUrl(method, uri).timeout(const Duration(seconds: 20));
    req.headers.set('Authorization', 'Bearer $token');
    req.headers.set('Accept', 'application/json');
    if (body != null) {
      req.headers.set('Content-Type', contentType);
      req.add(utf8.encode(body));
    }
    final res = await req.close().timeout(const Duration(seconds: 25));
    final text = await res.transform(utf8.decoder).join().timeout(const Duration(seconds: 15));
    final decoded = jsonDecode(text);
    if (decoded is! Map<String, dynamic>) {
      throw Exception('Unexpected Cloudflare response (HTTP ${res.statusCode})');
    }
    if (decoded['success'] != true) {
      final errs = decoded['errors'];
      final msg = (errs is List && errs.isNotEmpty && errs.first is Map)
          ? '${errs.first['message'] ?? 'Cloudflare API error'}'
          : 'Cloudflare API error (HTTP ${res.statusCode})';
      throw Exception(msg);
    }
    return decoded;
  }

  Future<void> _deployWithToken() async {
    final token = _tokenCtrl.text.trim();
    final workerName = _workerNameCtrl.text
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9-]'), '-')
        .replaceAll(RegExp(r'-+'), '-')
        .replaceAll(RegExp(r'^-|-$'), '');
    if (token.length < 20) {
      setState(() {
        _status = 'Paste a valid Cloudflare API Token (Edit Cloudflare Workers template).';
        _statusIsError = true;
      });
      return;
    }
    final name = workerName.isEmpty ? 'oryvexvpn-relay' : workerName;

    setState(() {
      _deploying = true;
      _status = 'Resolving Cloudflare account…';
      _statusIsError = false;
    });

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      // 1. Account ID
      final accRes = await _cfJson(client, 'GET', '/accounts?page=1&per_page=5', token);
      final accounts = accRes['result'];
      if (accounts is! List || accounts.isEmpty || accounts.first is! Map) {
        throw Exception('No Cloudflare account accessible with this token.');
      }
      final accountId = '${accounts.first['id']}';

      // 2. workers.dev subdomain
      setState(() => _status = 'Checking workers.dev subdomain…');
      final subRes = await _cfJson(client, 'GET', '/accounts/$accountId/workers/subdomain', token);
      final subdomain = '${(subRes['result'] as Map?)?['subdomain'] ?? ''}'.trim();
      if (subdomain.isEmpty) {
        throw Exception('No workers.dev subdomain enabled on your Cloudflare account.');
      }

      // 3. Upload ES module Worker + SECRET binding
      setState(() => _status = 'Uploading OryvexVPN Relay Worker ($name)…');
      final secret = _randomSecret(40);
      final boundary = '----OryvexRelayBoundary${Random.secure().nextInt(99999999)}';
      final metadata = jsonEncode(<String, dynamic>{
        'main_module': 'worker.js',
        'compatibility_date': '2026-01-01',
        'bindings': <Map<String, dynamic>>[
          <String, dynamic>{'type': 'secret_text', 'name': 'SECRET', 'text': secret},
        ],
      });
      final multipart = StringBuffer()
        ..write('--$boundary\r\n')
        ..write('Content-Disposition: form-data; name="metadata"\r\n')
        ..write('Content-Type: application/json\r\n\r\n')
        ..write(metadata)
        ..write('\r\n--$boundary\r\n')
        ..write('Content-Disposition: form-data; name="worker.js"; filename="worker.js"\r\n')
        ..write('Content-Type: application/javascript+module\r\n\r\n')
        ..write(kOryvexRelayWorkerSource)
        ..write('\r\n--$boundary--\r\n');

      await _cfJson(
        client,
        'PUT',
        '/accounts/$accountId/workers/scripts/$name',
        token,
        body: multipart.toString(),
        contentType: 'multipart/form-data; boundary=$boundary',
      );

      // 4. Enable workers.dev route
      setState(() => _status = 'Enabling workers.dev route…');
      await _cfJson(
        client,
        'POST',
        '/accounts/$accountId/workers/scripts/$name/subdomain',
        token,
        body: jsonEncode(<String, dynamic>{'enabled': true}),
      );

      final relayUrl = 'https://$name.$subdomain.workers.dev/?secret=$secret';

      // 5. Save into OryvexVPN Relay settings (never saves the Cloudflare API token!)
      await widget.controller.updateSettings((x) {
        x.globalRelayUrl = relayUrl;
        x.globalRelayEnabled = true;
      });
      _tokenCtrl.clear();

      if (!mounted) return;
      setState(() {
        _deploying = false;
        _status = 'OryvexVPN Relay deployed and enabled: https://$name.$subdomain.workers.dev';
        _statusIsError = false;
      });
      OxToast.show(context, 'OryvexVPN Relay deployed and enabled');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _deploying = false;
        _status = 'Deploy failed: $e';
        _statusIsError = true;
      });
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _testCurrentRelay() async {
    final raw = widget.controller.settings.globalRelayUrl.trim();
    if (raw.isEmpty) {
      setState(() {
        _status = 'Enter or deploy an OryvexVPN Relay URL first.';
        _statusIsError = true;
      });
      return;
    }
    setState(() {
      _testing = true;
      _status = 'Testing OryvexVPN Relay health…';
      _statusIsError = false;
    });
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final base = Uri.parse(raw);
      final params = Map<String, String>.from(base.queryParameters)..['health'] = '1';
      final healthUri = base.replace(queryParameters: params);
      final sw = Stopwatch()..start();
      final req = await client.getUrl(healthUri).timeout(const Duration(seconds: 10));
      final res = await req.close().timeout(const Duration(seconds: 10));
      final body = await res.transform(utf8.decoder).join().timeout(const Duration(seconds: 6));
      sw.stop();
      if (!mounted) return;
      if (res.statusCode == 200 && body.contains('ready')) {
        setState(() {
          _testing = false;
          _status = 'OryvexVPN Relay healthy (HTTP 200 · ${sw.elapsedMilliseconds} ms)';
          _statusIsError = false;
        });
      } else {
        setState(() {
          _testing = false;
          _status = 'Relay returned HTTP ${res.statusCode}. Check URL and ?secret= parameter.';
          _statusIsError = true;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _testing = false;
        _status = 'Relay test failed: $e';
        _statusIsError = true;
      });
    } finally {
      client.close(force: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = _deploying || _testing;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          18,
          16,
          18,
          MediaQuery.viewInsetsOf(context).bottom + 18,
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Icon(Icons.cell_tower_rounded, color: Ox.blue, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'OryvexVPN Relay Setup',
                      style: Ox.body(17, weight: FontWeight.w700),
                    ),
                  ),
                  IconButton(
                    onPressed: busy ? null : () => Navigator.of(context).pop(),
                    icon: Icon(Icons.close_rounded, color: Ox.secondary),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Deploy your own unified OryvexVPN Relay Worker on Cloudflare (supports Astral ECH/DoH, Towix, Fox, and Mirror fallback). Your API token is used once and never saved.',
                style: Ox.body(13, color: Ox.secondary),
              ),
              const SizedBox(height: 14),
              Text('Worker Name', style: Ox.body(12.5, weight: FontWeight.w600, color: Ox.secondary)),
              const SizedBox(height: 6),
              TextField(
                controller: _workerNameCtrl,
                enabled: !busy,
                style: Ox.code(13),
                decoration: InputDecoration(
                  hintText: 'oryvexvpn-relay',
                  isDense: true,
                  filled: true,
                  fillColor: Ox.field,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: Ox.hairlineSoft),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text('Cloudflare API Token', style: Ox.body(12.5, weight: FontWeight.w600, color: Ox.secondary)),
              const SizedBox(height: 6),
              TextField(
                controller: _tokenCtrl,
                enabled: !busy,
                obscureText: true,
                style: Ox.code(13),
                decoration: InputDecoration(
                  hintText: 'Edit Cloudflare Workers API Token',
                  isDense: true,
                  filled: true,
                  fillColor: Ox.field,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: Ox.hairlineSoft),
                  ),
                ),
              ),
              if (_status != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: (_statusIsError ? Ox.danger : Ox.ok).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: (_statusIsError ? Ox.danger : Ox.ok).withValues(alpha: 0.35),
                    ),
                  ),
                  child: Text(
                    _status!,
                    style: Ox.body(12.5, color: _statusIsError ? Ox.danger : Ox.ok),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              ElevatedButton.icon(
                onPressed: busy ? null : _deployWithToken,
                icon: _deploying
                    ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.cloud_upload_rounded, size: 18),
                label: Text(_deploying ? 'Deploying OryvexVPN Relay…' : 'Deploy OryvexVPN Relay'),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: busy ? null : _testCurrentRelay,
                    icon: const Icon(Icons.health_and_safety_outlined, size: 16),
                    label: Text(_testing ? 'Testing…' : 'Test Relay'),
                  ),
                  OutlinedButton.icon(
                    onPressed: busy
                        ? null
                        : () {
                            Clipboard.setData(const ClipboardData(text: kOryvexRelayWorkerSource));
                            OxToast.show(context, 'OryvexVPN Relay worker.js copied');
                          },
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    label: const Text('Copy worker.js'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
