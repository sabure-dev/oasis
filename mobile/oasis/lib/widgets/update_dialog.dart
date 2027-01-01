import 'package:flutter/material.dart';
import 'package:oasis/services/app_updater.dart';
import 'package:oasis/theme/oasis_tokens.dart';

/// Translucent in-app update dialog that downloads the latest APK from GitHub Releases
/// with live progress and launches the Android installer automatically.
class OasisUpdateDialog extends StatefulWidget {
  final AppUpdateInfo info;

  const OasisUpdateDialog({super.key, required this.info});

  static Future<void> checkAndPrompt(
    BuildContext context, {
    bool silent = false,
  }) async {
    if (!supportsInAppApkUpdate) return;
    final info = await checkForAppUpdate();
    if (!context.mounted) return;
    if (info == null) {
      if (!silent) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('You are on the latest version')),
        );
      }
      return;
    }
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => OasisUpdateDialog(info: info),
    );
  }

  @override
  State<OasisUpdateDialog> createState() => _OasisUpdateDialogState();
}

class _OasisUpdateDialogState extends State<OasisUpdateDialog> {
  bool _downloading = false;
  double _progress = 0.0;
  String? _error;

  Future<void> _startUpdate() async {
    setState(() {
      _downloading = true;
      _progress = 0.0;
      _error = null;
    });
    final result = await downloadAndInstallApk(
      widget.info,
      onProgress: (p) {
        if (mounted) setState(() => _progress = p);
      },
    );
    if (!mounted) return;
    if (result.ok) {
      Navigator.pop(context);
    } else {
      setState(() {
        _downloading = false;
        _error = result.error ??
            'Download failed or install was cancelled. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.oasis;
    final sizeMb = widget.info.sizeBytes > 0
        ? ' · ${(widget.info.sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB'
        : '';

    return buildOasisDialog(
      context,
      title: Text('Update available · v${widget.info.version}'),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Current: v${widget.info.currentVersion}$sizeMb',
              style: OasisText.caption.copyWith(color: p.textSecondary),
            ),
            if (widget.info.notes.isNotEmpty) ...[
              const SizedBox(height: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 160),
                child: SingleChildScrollView(
                  child: Text(
                    widget.info.notes,
                    style: OasisText.subtitle.copyWith(color: p.textPrimary),
                  ),
                ),
              ),
            ],
            if (_downloading) ...[
              const SizedBox(height: 16),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: _progress > 0 ? _progress : null,
                  minHeight: 6,
                  color: p.accent,
                  backgroundColor: p.accent.withValues(alpha: 0.16),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Downloading… ${(_progress * 100).round()}%',
                style: OasisText.caption.copyWith(
                  color: p.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: OasisText.caption.copyWith(color: OasisPalette.danger),
              ),
            ],
          ],
        ),
      ),
      actions: [
        if (!_downloading)
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Later'),
          ),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: p.accent,
            foregroundColor: p.onAccent,
          ),
          onPressed: _downloading ? null : _startUpdate,
          icon: const Icon(Icons.system_update_rounded, size: 18),
          label: Text(_downloading ? 'Updating…' : 'Download & Install'),
        ),
      ],
    );
  }
}
