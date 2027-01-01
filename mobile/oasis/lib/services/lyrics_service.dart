import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:oasis/models/track.dart';
import 'package:oasis/services/local_store.dart';

class LyricLine {
  final Duration timestamp;
  final String text;

  const LyricLine({required this.timestamp, required this.text});

  Map<String, dynamic> toJson() => {
        'ms': timestamp.inMilliseconds,
        'text': text,
      };

  factory LyricLine.fromJson(Map<String, dynamic> json) => LyricLine(
        timestamp: Duration(milliseconds: (json['ms'] as num?)?.toInt() ?? 0),
        text: json['text']?.toString() ?? '',
      );
}

class LyricsResult {
  final String trackKey;
  final List<LyricLine> syncedLines;
  final String plainLyrics;
  final bool instrumental;
  final String source;

  const LyricsResult({
    required this.trackKey,
    this.syncedLines = const [],
    this.plainLyrics = '',
    this.instrumental = false,
    this.source = 'LRCLIB',
  });

  bool get hasSynced => syncedLines.isNotEmpty;
  bool get hasPlain => plainLyrics.trim().isNotEmpty;
  bool get isEmpty => !instrumental && !hasSynced && !hasPlain;

  Map<String, dynamic> toJson() => {
        'trackKey': trackKey,
        'syncedLines': syncedLines.map((l) => l.toJson()).toList(),
        'plainLyrics': plainLyrics,
        'instrumental': instrumental,
        'source': source,
      };

  factory LyricsResult.fromJson(Map<String, dynamic> json) => LyricsResult(
        trackKey: json['trackKey']?.toString() ?? '',
        syncedLines: (json['syncedLines'] as List<dynamic>? ?? const [])
            .map(
              (e) => LyricLine.fromJson(Map<String, dynamic>.from(e as Map)),
            )
            .toList(),
        plainLyrics: json['plainLyrics']?.toString() ?? '',
        instrumental: json['instrumental'] == true,
        source: json['source']?.toString() ?? 'LRCLIB',
      );
}

/// Fetches synced LRC & plain lyrics from free, CORS-enabled LRCLIB API
/// with intelligent title/artist cleanup for Internet Archive & uploaded tracks.
class LyricsService {
  LyricsService._();
  static final LyricsService instance = LyricsService._();

  final Dio _dio = Dio(
    BaseOptions(
      baseUrl: 'https://lrclib.net/api',
      connectTimeout: const Duration(seconds: 6),
      receiveTimeout: const Duration(seconds: 10),
    ),
  );

  static final RegExp _lrcLineRe =
      RegExp(r'\[(\d{1,2}):(\d{2})(?:[.:](\d{1,3}))?\](.*)');
  static final RegExp _leadingNumRe = RegExp(r'^\s*\d{1,3}\s*[-._)]\s*');
  static final RegExp _extRe =
      RegExp(r'\.(mp3|flac|m4a|wav|ogg|opus|aac|webm)$', caseSensitive: false);
  static final RegExp _parenNoiseRe = RegExp(
    r'\s*[\(\[](live|remaster(?:ed)?(?:\s*\d{4})?|official.*|audio|video|lyrics?|hq|hd|explicit|clean|demo|bootleg|mono|stereo|\d{4})[\)\]]',
    caseSensitive: false,
  );

  static String cleanTitle(String raw) {
    var s = raw.replaceAll(_extRe, '').replaceAll(_leadingNumRe, '').trim();
    s = s.replaceAll('_', ' ').replaceAll(_parenNoiseRe, '').trim();
    s = s.replaceAll(RegExp(r'\s+'), ' ');
    return s;
  }

  static String cleanArtist(String raw) {
    var s = raw.trim();
    if (s.toLowerCase() == 'unknown' || s.toLowerCase() == 'various artists') {
      return '';
    }
    return s.replaceAll(RegExp(r'\s+'), ' ');
  }

  static List<LyricLine> parseLrc(String lrc) {
    final lines = <LyricLine>[];
    for (final rawLine in lrc.split('\n')) {
      final matches = _lrcLineRe.allMatches(rawLine).toList();
      if (matches.isEmpty) continue;
      final text = (matches.last.group(4) ?? '').trim();
      if (text.isEmpty) continue;
      for (final m in matches) {
        final min = int.tryParse(m.group(1) ?? '0') ?? 0;
        final sec = int.tryParse(m.group(2) ?? '0') ?? 0;
        final fracRaw = m.group(3) ?? '0';
        final ms = fracRaw.length == 3
            ? int.tryParse(fracRaw) ?? 0
            : (fracRaw.length == 2
                ? (int.tryParse(fracRaw) ?? 0) * 10
                : (int.tryParse(fracRaw) ?? 0) * 100);
        lines.add(
          LyricLine(
            timestamp: Duration(minutes: min, seconds: sec, milliseconds: ms),
            text: text,
          ),
        );
      }
    }
    lines.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    return lines;
  }

  LyricsResult? _fromApiMap(String key, Map<String, dynamic> map) {
    final instrumental = map['instrumental'] == true;
    final syncedRaw = map['syncedLyrics']?.toString() ?? '';
    final plainRaw = map['plainLyrics']?.toString() ?? '';
    final synced = syncedRaw.isNotEmpty ? parseLrc(syncedRaw) : <LyricLine>[];
    final res = LyricsResult(
      trackKey: key,
      syncedLines: synced,
      plainLyrics: plainRaw,
      instrumental: instrumental,
    );
    return res.isEmpty ? null : res;
  }

  Future<LyricsResult?> getLyricsForTrack(
    Track track, {
    required LocalStore store,
    bool forceRefresh = false,
  }) async {
    final key = track.id;
    if (!forceRefresh) {
      final cachedRaw = store.getCachedLyrics(key);
      if (cachedRaw != null) {
        try {
          return LyricsResult.fromJson(
            jsonDecode(cachedRaw) as Map<String, dynamic>,
          );
        } catch (_) {}
      }
    }

    final title = cleanTitle(track.title);
    final artist = cleanArtist(track.artist);
    if (title.isEmpty) return null;

    // 1. Exact/duration-assisted /api/get when artist is known
    if (artist.isNotEmpty) {
      try {
        final resp = await _dio.get<dynamic>(
          '/get',
          queryParameters: {
            'track_name': title,
            'artist_name': artist,
            if (track.duration > 0) 'duration': track.duration,
          },
        );
        if (resp.data is Map) {
          final parsed = _fromApiMap(
            key,
            Map<String, dynamic>.from(resp.data as Map),
          );
          if (parsed != null) {
            await store.setCachedLyrics(key, jsonEncode(parsed.toJson()));
            return parsed;
          }
        }
      } catch (_) {}
    }

    // 2. Fuzzy /api/search fallback (works well for Internet Archive titles)
    try {
      final q = artist.isNotEmpty ? '$artist $title' : title;
      final resp = await _dio.get<dynamic>(
        '/search',
        queryParameters: {'q': q},
      );
      if (resp.data is List) {
        final list = (resp.data as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        if (list.isNotEmpty) {
          // Prefer entries with synced lyrics and close duration
          list.sort((a, b) {
            final aSync =
                (a['syncedLyrics']?.toString().isNotEmpty ?? false) ? 1 : 0;
            final bSync =
                (b['syncedLyrics']?.toString().isNotEmpty ?? false) ? 1 : 0;
            if (aSync != bSync) return bSync - aSync;
            if (track.duration > 0) {
              final aDiff =
                  ((a['duration'] as num?)?.toDouble() ?? 0 - track.duration)
                      .abs();
              final bDiff =
                  ((b['duration'] as num?)?.toDouble() ?? 0 - track.duration)
                      .abs();
              return aDiff.compareTo(bDiff);
            }
            return 0;
          });
          final parsed = _fromApiMap(key, list.first);
          if (parsed != null) {
            await store.setCachedLyrics(key, jsonEncode(parsed.toJson()));
            return parsed;
          }
        }
      }
    } catch (e) {
      debugPrint('Lyrics fetch error: $e');
    }
    return null;
  }
}
