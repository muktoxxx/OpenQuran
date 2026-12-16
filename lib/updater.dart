import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

/// In-app updates from the project's GitHub releases, mirroring OmniCore:
/// one dynamic button (Check -> Download -> progress -> Install), the APK
/// downloads inside the app (no browser), then Android's installer opens.
const _channel = MethodChannel('app.openquran/updater');
const _latestReleaseUrl =
    'https://api.github.com/repos/muktoxxx/OpenQuran/releases/latest';

class ReleaseInfo {
  const ReleaseInfo({
    required this.version,
    required this.apkUrl,
    required this.apkSize,
    required this.notes,
  });
  final String version;
  final String apkUrl;
  final int apkSize;
  final String notes;
}

/// Parses a GitHub "latest release" payload; null when it has no APK asset.
ReleaseInfo? parseLatestRelease(Map<String, dynamic> json) {
  final tag = (json['tag_name'] as String? ?? '').replaceFirst('v', '');
  if (tag.isEmpty) return null;
  for (final asset in (json['assets'] as List? ?? const [])) {
    final a = asset as Map<String, dynamic>;
    final name = a['name'] as String? ?? '';
    final url = a['browser_download_url'] as String? ?? '';
    if (name.toLowerCase().endsWith('.apk') && url.startsWith('https://')) {
      return ReleaseInfo(
        version: tag,
        apkUrl: url,
        apkSize: (a['size'] as num?)?.toInt() ?? 0,
        notes: (json['body'] as String? ?? '').trim(),
      );
    }
  }
  return null;
}

/// Positive when [a] is newer than [b] (dotted numeric compare).
int compareVersions(String a, String b) {
  final pa = a.split('.').map((s) => int.tryParse(s) ?? 0).toList();
  final pb = b.split('.').map((s) => int.tryParse(s) ?? 0).toList();
  for (var i = 0; i < 3; i++) {
    final d = (i < pa.length ? pa[i] : 0) - (i < pb.length ? pb[i] : 0);
    if (d != 0) return d;
  }
  return 0;
}

enum _Phase { idle, checking, downloading, ready, error }

class UpdateSection extends StatefulWidget {
  const UpdateSection({super.key});

  @override
  State<UpdateSection> createState() => _UpdateSectionState();
}

class _UpdateSectionState extends State<UpdateSection> {
  String? _installed;
  ReleaseInfo? _latest;
  DateTime? _lastChecked;
  _Phase _phase = _Phase.idle;
  double? _progress;
  String? _error;
  String? _apkPath;
  bool _checkedOnce = false;

  @override
  void initState() {
    super.initState();
    _loadInstalled().then((_) => _check());
  }

  Future<void> _loadInstalled() async {
    try {
      final v = await _channel.invokeMethod<String>('appVersion');
      if (mounted) setState(() => _installed = v);
    } on PlatformException {
      // Non-Android / older build: version row shows a dash.
    } on MissingPluginException {
      // Same as above.
    }
  }

  bool get _updateAvailable =>
      _installed != null &&
      _latest != null &&
      compareVersions(_latest!.version, _installed!) > 0;

  Future<void> _check() async {
    setState(() {
      _phase = _Phase.checking;
      _error = null;
    });
    try {
      final res = await http
          .get(Uri.parse(_latestReleaseUrl),
              headers: {'Accept': 'application/vnd.github+json'})
          .timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) {
        throw Exception('GitHub answered ${res.statusCode}.');
      }
      final info =
          parseLatestRelease(jsonDecode(res.body) as Map<String, dynamic>);
      if (!mounted) return;
      setState(() {
        _latest = info;
        _lastChecked = DateTime.now();
        _checkedOnce = true;
        _phase = _Phase.idle;
        if (info == null) _error = 'Latest release has no APK yet.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _phase = _Phase.error;
        _error = 'Could not check for updates. Check your connection.';
      });
    }
  }

  Future<void> _download() async {
    final info = _latest;
    if (info == null) return;
    setState(() {
      _phase = _Phase.downloading;
      _progress = 0;
      _error = null;
    });
    try {
      final dir = await _channel.invokeMethod<String>('cacheDir');
      if (dir == null) throw Exception('No download folder.');
      final path = '$dir/openquran-${info.version}.apk';
      final req = http.Request('GET', Uri.parse(info.apkUrl));
      final res = await http.Client().send(req);
      if (res.statusCode != 200) {
        throw Exception('Download answered ${res.statusCode}.');
      }
      final total = res.contentLength ?? info.apkSize;
      final file = File(path);
      final sink = file.openWrite();
      var received = 0;
      await for (final chunk in res.stream) {
        sink.add(chunk);
        received += chunk.length;
        if (mounted && total > 0) {
          setState(() => _progress = received / total);
        }
      }
      await sink.close();
      if (info.apkSize > 0 && received != info.apkSize) {
        await file.delete().catchError((_) => file);
        throw Exception('Download was incomplete. Try again.');
      }
      if (!mounted) return;
      setState(() {
        _apkPath = path;
        _phase = _Phase.ready;
        _progress = null;
      });
      await _install();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _phase = _Phase.error;
        _progress = null;
        _error = e is Exception
            ? e.toString().replaceFirst('Exception: ', '')
            : 'Download failed. Try again.';
      });
    }
  }

  Future<void> _install() async {
    final path = _apkPath;
    if (path == null) return;
    try {
      final ok = await _channel.invokeMethod<bool>('installApk', path);
      if (ok != true && mounted) {
        setState(() => _error =
            'Allow "Install unknown apps" for OpenQuran, then tap Install.');
      }
    } on PlatformException catch (e) {
      if (mounted) {
        setState(() => _error = e.message ?? 'Could not open the installer.');
      }
    }
  }

  String _stamp(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')} '
      '${t.day.toString().padLeft(2, '0')}-${t.month.toString().padLeft(2, '0')}-'
      '${(t.year % 100).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final String label;
    final VoidCallback? action;
    switch (_phase) {
      case _Phase.checking:
        label = 'Checking…';
        action = null;
      case _Phase.downloading:
        final pct =
            _progress == null ? '' : ' ${(_progress! * 100).round()}%';
        label = 'Downloading$pct';
        action = null;
      case _Phase.ready:
        label = 'Install ${_latest?.version ?? ''}';
        action = _install;
      case _Phase.error:
        label = 'Retry';
        action = _updateAvailable ? _download : _check;
      case _Phase.idle:
        if (!_checkedOnce) {
          label = 'Check for updates';
          action = _check;
        } else if (_updateAvailable) {
          label = 'Download ${_latest!.version}';
          action = _download;
        } else {
          label = 'Up to date';
          action = null;
        }
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('App update', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            _row('Installed', _installed ?? '—'),
            _row('Latest', _latest?.version ?? '—'),
            _row('Last checked',
                _lastChecked == null ? 'never' : _stamp(_lastChecked!)),
            if (_phase == _Phase.downloading) ...[
              const SizedBox(height: 8),
              LinearProgressIndicator(value: _progress),
            ],
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
            ],
            const SizedBox(height: 12),
            FilledButton(onPressed: action, child: Text(label)),
            if (_checkedOnce && !_updateAvailable && _phase == _Phase.idle)
              TextButton(onPressed: _check, child: const Text('Check again')),
            if (_updateAvailable && (_latest?.notes.isNotEmpty ?? false)) ...[
              const SizedBox(height: 8),
              Text(_latest!.notes, style: theme.textTheme.bodySmall),
            ],
          ],
        ),
      ),
    );
  }

  Widget _row(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [Text(k), Text(v)],
        ),
      );
}
