import 'package:flutter/material.dart';

import '../../core/cloudflare_relay.dart';
import '../../core/controller.dart';
import '../../core/platform_links.dart';
import '../theme.dart';
import 'motion.dart';

/// Optional Cloudflare Relay card shown inside the Astral route.
/// Off by default — clearly informs the user it is optional and improves reliability
/// on heavily restricted networks by routing ECH DoH (--ech-dns) and signed Astral server list updates via Cloudflare Edge.
class AstralRelayCard extends StatefulWidget {
  const AstralRelayCard({super.key, required this.controller});

  final CoreController controller;

  @override
  State<AstralRelayCard> createState() => _AstralRelayCardState();
}

class _AstralRelayCardState extends State<AstralRelayCard> {
  late final TextEditingController _urlCtrl = TextEditingController(
    text: widget.controller.settings.astralRelayUrl,
  );
  bool _testing = false;
  String? _statusMsg;
  bool _statusOk = false;

  @override
  void didUpdateWidget(covariant AstralRelayCard old) {
    super.didUpdateWidget(old);
    final saved = widget.controller.settings.astralRelayUrl;
    if (_urlCtrl.text.trim() != saved.trim() && saved.trim().isNotEmpty) {
      _urlCtrl.text = saved;
    }
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveUrl() async {
    final raw = _urlCtrl.text.trim();
    if (raw.isEmpty) {
      await widget.controller.updateSettings((s) {
        s.astralRelayUrl = '';
        s.astralRelayEnabled = false;
      });
      if (mounted) {
        setState(() {
          _statusMsg = 'Cloudflare Relay cleared. Astral will connect directly.';
          _statusOk = true;
        });
      }
      return;
    }
    final uri = Uri.tryParse(raw);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      setState(() {
        _statusMsg = 'Use a full https:// relay URL (e.g. https://oryvex-astral-xxxx.workers.dev/?secret=...).';
        _statusOk = false;
      });
      return;
    }
    await widget.controller.updateSettings((s) {
      s.astralRelayUrl = raw;
      s.astralRelayEnabled = true;
    });
    if (mounted) {
      setState(() {
        _statusMsg = 'Optional Cloudflare Relay saved and enabled.';
        _statusOk = true;
      });
    }
  }

  Future<void> _testRelay() async {
    final raw = _urlCtrl.text.trim().isNotEmpty
        ? _urlCtrl.text.trim()
        : widget.controller.settings.astralRelayUrl.trim();
    if (raw.isEmpty) {
      setState(() {
        _statusMsg = 'Deploy or paste a Cloudflare Relay URL first.';
        _statusOk = false;
      });
      return;
    }
    setState(() {
      _testing = true;
      _statusMsg = null;
    });
    final ms = await CloudflareRelayClient.testRelayUrl(raw);
    if (!mounted) return;
    setState(() {
      _testing = false;
      if (ms != null) {
        _statusMsg = 'Cloudflare Relay healthy ($ms ms). Ready for Astral.';
        _statusOk = true;
      } else {
        _statusMsg = 'Relay did not respond. Check the URL, secret, or network.';
        _statusOk = false;
      }
    });
  }

  Future<void> _openDeployDialog() async {
    final deployedUrl = await showOxDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _AstralCloudflareDeployDialog(),
    );
    if (!mounted || deployedUrl == null || deployedUrl.isEmpty) return;
    _urlCtrl.text = deployedUrl;
    await widget.controller.updateSettings((s) {
      s.astralRelayUrl = deployedUrl;
      s.astralRelayEnabled = true;
    });
    if (mounted) {
      setState(() {
        _statusMsg = 'Cloudflare Relay deployed and activated for Astral.';
        _statusOk = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.controller.settings;
    final enabled = s.astralRelayEnabled;
    final hasUrl = s.astralRelayUrl.trim().isNotEmpty;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Ox.darkMode ? const Color(0xFF0A1120) : Ox.canvas,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: enabled && hasUrl ? Ox.blue.withValues(alpha: 0.55) : Ox.hairlineSoft,
          width: 1.1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.cloud_outlined,
                size: 18,
                color: enabled && hasUrl ? Ox.blue : Ox.secondary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Cloudflare Relay',
                  style: Ox.body(14.5, weight: FontWeight.w600),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Ox.blueWash,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: Ox.blue.withValues(alpha: 0.35)),
                ),
                child: Text(
                  'OPTIONAL',
                  style: Ox.code(10, weight: FontWeight.w700, color: Ox.blue),
                ),
              ),
              const SizedBox(width: 8),
              Switch(
                value: enabled,
                onChanged: (v) async {
                  if (v && s.astralRelayUrl.trim().isEmpty && _urlCtrl.text.trim().isEmpty) {
                    setState(() {
                      _statusMsg = 'Deploy a personal Cloudflare Relay or paste a URL below to enable.';
                      _statusOk = false;
                    });
                    return;
                  }
                  await widget.controller.updateSettings((x) {
                    if (v && x.astralRelayUrl.trim().isEmpty) {
                      x.astralRelayUrl = _urlCtrl.text.trim();
                    }
                    x.astralRelayEnabled = v;
                  });
                },
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Optional: you can enable a personal Cloudflare Worker Relay (like Fox Relay) for better speed and reliability on heavily filtered networks. Astral also works without it.',
            style: Ox.body(12.5, color: Ox.secondary, height: 1.4),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _urlCtrl,
                  autocorrect: false,
                  enableSuggestions: false,
                  style: Ox.code(12.5),
                  decoration: const InputDecoration(
                    isDense: true,
                    labelText: 'Cloudflare Relay URL',
                    hintText: 'https://oryvex-astral-xxxx.workers.dev/?secret=...',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonal(
                onPressed: _saveUrl,
                child: const Text('Save'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(
                onPressed: _openDeployDialog,
                icon: Icon(Icons.cloud_upload_outlined, size: 17),
                label: const Text('Deploy CF relay'),
              ),
              OutlinedButton.icon(
                onPressed: _testing ? null : _testRelay,
                icon: _testing
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(Icons.network_check_rounded, size: 17),
                label: Text(_testing ? 'Testing...' : 'Test relay'),
              ),
            ],
          ),
          if (_statusMsg != null) ...[
            const SizedBox(height: 10),
            Text(
              _statusMsg!,
              style: Ox.body(12.5, color: _statusOk ? Ox.success : Ox.warn, weight: FontWeight.w500),
            ),
          ],
        ],
      ),
    );
  }
}

class _AstralCloudflareDeployDialog extends StatefulWidget {
  const _AstralCloudflareDeployDialog();

  @override
  State<_AstralCloudflareDeployDialog> createState() => _AstralCloudflareDeployDialogState();
}

class _AstralCloudflareDeployDialogState extends State<_AstralCloudflareDeployDialog> {
  final _token = TextEditingController();
  final _client = CloudflareRelayClient();
  List<CloudflareAccount> _accounts = const [];
  CloudflareAccount? _account;
  String? _error;
  bool _busy = false;
  bool _loaded = false;
  bool _showToken = false;

  @override
  void dispose() {
    _token.clear();
    _token.dispose();
    _client.close();
    super.dispose();
  }

  Future<void> _openTemplate() async {
    final ok = await openCloudflareTemplate(CloudflareRelayClient.tokenTemplateUrl);
    if (!mounted) return;
    if (!ok) {
      setState(() => _error = 'Could not open Cloudflare in your browser.');
    }
  }

  Future<void> _loadAccounts() async {
    final token = _token.text.trim();
    if (token.isEmpty) {
      setState(() => _error = 'Paste a scoped Cloudflare API token first.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _loaded = false;
    });
    try {
      final accounts = await _client.listAccounts(token);
      if (!mounted) return;
      setState(() {
        _accounts = accounts;
        _account = accounts.first;
        _loaded = true;
      });
    } on CloudflareRelayException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deploy() async {
    final token = _token.text.trim();
    final account = _account;
    if (token.isEmpty || account == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final deployment = await _client.deployAstralRelay(token: token, account: account);
      try {
        await CloudflareRelayStore.remember(deployment);
      } catch (_) {}
      if (!mounted) return;
      _token.clear();
      Navigator.of(context).pop(deployment.relayUrl ?? deployment.publicUrl);
    } on CloudflareRelayException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Deployment did not finish. The API token was not saved.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 520, maxHeight: MediaQuery.sizeOf(context).height - 48),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.cloud_upload_outlined, color: Ox.blue, size: 24),
                  const SizedBox(width: 10),
                  Expanded(child: Text('Deploy Astral Cloudflare Relay', style: Ox.headline(22))),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: _busy ? null : () => Navigator.of(context).pop(),
                    icon: Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Optional: deploy a private Cloudflare Worker on your own account to route Astral WebTunnel traffic over Cloudflare Edge (HTTPS port 443). Your API token is kept in memory only and never saved.',
                style: Ox.body(13.5, color: Ox.secondary, height: 1.45),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _token,
                enabled: !_busy,
                obscureText: !_showToken,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  labelText: 'Cloudflare API token',
                  hintText: 'Paste a scoped token (Workers Scripts Edit + Account Settings Read)',
                  suffixIcon: IconButton(
                    tooltip: _showToken ? 'Hide token' : 'Show token',
                    onPressed: () => setState(() => _showToken = !_showToken),
                    icon: Icon(_showToken ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                  ),
                ),
                onChanged: (_) => setState(() {
                  _loaded = false;
                  _accounts = const [];
                  _account = null;
                }),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _busy ? null : _openTemplate,
                  icon: Icon(Icons.open_in_new_rounded, size: 17),
                  label: const Text('Open Token Template'),
                ),
              ),
              const SizedBox(height: 8),
              if (!_loaded)
                FilledButton.tonalIcon(
                  onPressed: _busy ? null : _loadAccounts,
                  icon: Icon(Icons.manage_search_rounded),
                  label: const Text('Validate token and load accounts'),
                )
              else ...[
                DropdownButtonFormField<CloudflareAccount>(
                  value: _account,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Cloudflare account'),
                  items: [
                    for (final a in _accounts)
                      DropdownMenuItem(value: a, child: Text(a.name, overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: _busy ? null : (v) => setState(() => _account = v),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _busy || _account == null ? null : _deploy,
                  icon: Icon(Icons.rocket_launch_rounded),
                  label: const Text('Deploy and enable for Astral'),
                ),
              ],
              if (_busy) ...[
                const SizedBox(height: 14),
                const LinearProgressIndicator(),
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: Ox.body(13, color: Ox.warn)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
