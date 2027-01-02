import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:oasis/models/track.dart';
import 'package:oasis/services/api_service.dart';
import 'package:oasis/services/media_io.dart';
import 'package:oasis/theme/oasis_tokens.dart';

/// Spotify / Apple Music-style shareable lyric quote card generator.
/// Users pick 1–4 lines, choose a backdrop style, and export a crisp 3x PNG.
class LyricQuoteCardSheet extends StatefulWidget {
  final Track track;
  final List<String> allLines;
  final int initialIndex;
  final Color accentColor;

  const LyricQuoteCardSheet({
    super.key,
    required this.track,
    required this.allLines,
    required this.initialIndex,
    required this.accentColor,
  });

  static Future<void> show(
    BuildContext context, {
    required Track track,
    required List<String> allLines,
    required int initialIndex,
    required Color accentColor,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => LyricQuoteCardSheet(
        track: track,
        allLines: allLines,
        initialIndex: initialIndex,
        accentColor: accentColor,
      ),
    );
  }

  @override
  State<LyricQuoteCardSheet> createState() => _LyricQuoteCardSheetState();
}

enum _QuoteCardTone { accent, obsidian, pearl }

class _LyricQuoteCardSheetState extends State<LyricQuoteCardSheet> {
  final GlobalKey _cardKey = GlobalKey();
  late final Set<int> _selectedIndices;
  _QuoteCardTone _tone = _QuoteCardTone.accent;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _selectedIndices = {
      widget.initialIndex.clamp(0, widget.allLines.length - 1),
    };
  }

  List<String> get _selectedLines {
    final sorted = _selectedIndices.toList()..sort();
    return [for (final i in sorted) widget.allLines[i]];
  }

  void _toggleLine(int index) {
    setState(() {
      if (_selectedIndices.contains(index)) {
        if (_selectedIndices.length > 1) _selectedIndices.remove(index);
      } else if (_selectedIndices.length < 4) {
        _selectedIndices.add(index);
      }
    });
  }

  Future<void> _exportPng() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final boundary = _cardKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) throw Exception('Preview is not ready');
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) throw Exception('Could not render PNG');
      final bytes = byteData.buffer.asUint8List();
      final slug = widget.track.title
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
          .replaceAll(RegExp(r'^_+|_+$'), '');
      final filename = 'oasis_quote_${slug.isEmpty ? 'lyrics' : slug}.png';
      final saved = await savePngBytes(filename, bytes);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(
              saved != null ? 'Saved quote card: $saved' : 'Quote card saved',
            ),
          ),
        );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(content: Text('Could not export image: $e')),
        );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.oasis;
    final coverUrl = ApiService.resolveCoverUrl(widget.track.albumCover);
    final windowStart =
        (widget.initialIndex - 2).clamp(0, widget.allLines.length - 1);
    final windowEnd =
        (widget.initialIndex + 5).clamp(0, widget.allLines.length);

    final (bgStart, bgEnd, fg, subFg) = switch (_tone) {
      _QuoteCardTone.accent => (
          HSLColor.fromColor(widget.accentColor)
              .withLightness(0.30)
              .withSaturation(0.55)
              .toColor(),
          HSLColor.fromColor(widget.accentColor)
              .withLightness(0.14)
              .withSaturation(0.48)
              .toColor(),
          Colors.white,
          Colors.white70,
        ),
      _QuoteCardTone.obsidian => (
          const Color(0xFF1F2128),
          const Color(0xFF0E0F13),
          Colors.white,
          Colors.white60,
        ),
      _QuoteCardTone.pearl => (
          const Color(0xFFF6F4EF),
          const Color(0xFFE7E2D8),
          const Color(0xFF19191D),
          const Color(0xFF5D5B55),
        ),
    };

    return AppleGlassSheet(
      tintColor: p.accent,
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.86,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(
                    'Share lyric quote',
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${_selectedIndices.length}/4 lines',
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              // Live rendered PNG preview card
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 360),
                  child: RepaintBoundary(
                    key: _cardKey,
                    child: Container(
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(22),
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [bgStart, bgEnd],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.30),
                            blurRadius: 24,
                            offset: const Offset(0, 12),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              OasisArtwork(
                                url: coverUrl,
                                size: 46,
                                radius: 10,
                                fallbackColor: widget.accentColor,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      widget.track.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: fg,
                                        fontSize: 15,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      widget.track.artist,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: subFg,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 20),
                          for (final line in _selectedLines)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Text(
                                line,
                                style: TextStyle(
                                  fontFamily: 'Manrope',
                                  color: fg,
                                  fontSize:
                                      _selectedLines.length >= 3 ? 19 : 22,
                                  fontWeight: FontWeight.w800,
                                  height: 1.24,
                                  letterSpacing: -0.4,
                                ),
                              ),
                            ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              Icon(
                                Icons.graphic_eq_rounded,
                                size: 14,
                                color: subFg,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                'oasis',
                                style: TextStyle(
                                  fontFamily: 'Manrope',
                                  color: subFg,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.1,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              // Tone swatches
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final item in const [
                    (_QuoteCardTone.accent, 'Cover'),
                    (_QuoteCardTone.obsidian, 'Dark'),
                    (_QuoteCardTone.pearl, 'Light'),
                  ])
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: ChoiceChip(
                        label: Text(item.$2),
                        selected: _tone == item.$1,
                        onSelected: (_) => setState(() => _tone = item.$1),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'Tap lines to include (up to 4)',
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              for (var i = windowStart; i < windowEnd; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => _toggleLine(i),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: _selectedIndices.contains(i)
                            ? p.accent.withValues(alpha: 0.18)
                            : p.surface.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: _selectedIndices.contains(i)
                              ? p.accent.withValues(alpha: 0.65)
                              : Colors.transparent,
                        ),
                      ),
                      child: Text(
                        widget.allLines[i],
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: _selectedIndices.contains(i)
                              ? p.textPrimary
                              : p.textSecondary,
                          fontSize: 13.5,
                          fontWeight: _selectedIndices.contains(i)
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        final text =
                            '${_selectedLines.join('\n')}\n— ${widget.track.title}, ${widget.track.artist}';
                        Clipboard.setData(ClipboardData(text: text));
                        ScaffoldMessenger.of(context)
                          ..clearSnackBars()
                          ..showSnackBar(
                            const SnackBar(content: Text('Copied quote text')),
                          );
                      },
                      icon: const Icon(Icons.copy_rounded, size: 17),
                      label: const Text('Copy text'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: p.accent,
                        foregroundColor: p.onAccent,
                      ),
                      onPressed: _saving ? null : _exportPng,
                      icon: _saving
                          ? SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: p.onAccent,
                              ),
                            )
                          : const Icon(Icons.download_rounded, size: 18),
                      label: const Text('Save PNG'),
                    ),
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
