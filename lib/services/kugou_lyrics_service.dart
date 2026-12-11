import 'dart:convert';
import 'package:dio/dio.dart';
import '../data/models/lyrics.dart';

/// Service to fetch synchronized lyrics from Kugou's public mobile lyrics API.
/// Used as a fallback when LRCLIB has no synced lyrics available.
class KugouLyricsService {
  final Dio _dio;

  KugouLyricsService({Dio? dio})
      : _dio = dio ??
            Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 10),
              headers: {
                'User-Agent':
                    'Android712-AndroidPhone-8983-18-0-NetMusic-wifi',
              },
            ));

  /// Attempts to fetch synchronized lyrics for a song.
  Future<Lyrics?> getLyrics(String title, String artist, {int duration = 0}) async {
    try {
      // 1. Clean track title from tags like "(Official Video)", "[Lyrics]"
      final cleanTitle = title
          .replaceAll(
              RegExp(
                  r'\s*[\(\[](official|music video|lyric|audio|video|feat\.|ft\.).*?[\)\]]',
                  caseSensitive: false),
              '')
          .trim();

      final keyword = Uri.encodeComponent('$cleanTitle $artist');
      final searchUrl =
          'http://mobilecdn.kugou.com/api/v3/search/song?format=json&keyword=$keyword&page=1&pagesize=5';

      final searchRes = await _dio.get(searchUrl);
      if (searchRes.statusCode != 200 || searchRes.data == null) return null;

      final data = searchRes.data is Map<String, dynamic>
          ? searchRes.data as Map<String, dynamic>
          : jsonDecode(searchRes.data.toString()) as Map<String, dynamic>;

      final list = (data['data']?['info'] as List?) ?? [];
      if (list.isEmpty) return null;

      // 2. Filter candidate by duration tolerance (±5s) if duration is provided
      Map<String, dynamic>? selectedTrack;
      if (duration > 0) {
        for (final item in list) {
          final itemDur = (item['duration'] as num?)?.toInt() ?? 0;
          if (itemDur > 0 && (itemDur - duration).abs() <= 5) {
            selectedTrack = item as Map<String, dynamic>;
            break;
          }
        }
      }
      selectedTrack ??= list.first as Map<String, dynamic>;

      final hash = selectedTrack['hash']?.toString();
      final trackDurMs =
          ((selectedTrack['duration'] as num?)?.toInt() ?? duration) * 1000;
      if (hash == null || hash.isEmpty) return null;

      // 3. Search for available lyrics candidates for this hash
      final lyricSearchUrl =
          'https://krcs.kugou.com/search?ver=1&man=yes&client=mobi&keyword=&duration=$trackDurMs&hash=$hash';
      final lyricSearchRes = await _dio.get(lyricSearchUrl);
      final lyricSearchData = lyricSearchRes.data is Map<String, dynamic>
          ? lyricSearchRes.data as Map<String, dynamic>
          : jsonDecode(lyricSearchRes.data.toString()) as Map<String, dynamic>;

      final candidates = (lyricSearchData['candidates'] as List?) ?? [];
      if (candidates.isEmpty) return null;

      final candidate = candidates.first as Map<String, dynamic>;
      final id = candidate['id'];
      final accesskey = candidate['accesskey'];
      if (id == null || accesskey == null) return null;

      // 4. Download and decode the Base64 LRC content
      final downloadUrl =
          'https://lyrics.kugou.com/download?ver=1&client=pc&id=$id&accesskey=$accesskey&fmt=lrc&charset=utf8';
      final downloadRes = await _dio.get(downloadUrl);
      final downloadData = downloadRes.data is Map<String, dynamic>
          ? downloadRes.data as Map<String, dynamic>
          : jsonDecode(downloadRes.data.toString()) as Map<String, dynamic>;

      final base64Content = downloadData['content']?.toString();
      if (base64Content == null || base64Content.isEmpty) return null;

      final lrcString = utf8.decode(base64.decode(base64Content));
      return _parseLrc(lrcString);
    } catch (_) {
      return null;
    }
  }

  static Lyrics? _parseLrc(String lrc) {
    final lines = <SyncedLine>[];
    final buffer = StringBuffer();

    for (final rawLine in lrc.split('\n')) {
      final trimmed = rawLine.trim();
      if (trimmed.isEmpty) continue;

      // Filter out header metadata like [ti:...], [ar:...], [by:...], [hash:...]
      if (RegExp(r'^\[(ti|ar|al|by|hash|sign|qq|total|offset):',
              caseSensitive: false)
          .hasMatch(trimmed)) {
        continue;
      }

      // Matches one or more [mm:ss.xx] or [mm:ss] tags on the line
      final timeTagRegex = RegExp(r'\[(\d+):(\d+\.?\d*)\]');
      final matches = timeTagRegex.allMatches(trimmed).toList();
      if (matches.isNotEmpty) {
        final text = trimmed.replaceAll(timeTagRegex, '').trim();
        if (text.isNotEmpty) {
          for (final match in matches) {
            final minutes = int.tryParse(match.group(1)!);
            final seconds = double.tryParse(match.group(2)!);
            if (minutes == null || seconds == null) continue;
            final timestamp = minutes * 60.0 + seconds;

            // Filter out pre-roll credit tags that often clutter the first few seconds
            if (timestamp < 15.0 &&
                RegExp(r'^(lyrics|composed|written|produced|arranged|mixed|mastered|vocals)\s*by[:：]|^(作词|作曲|编曲|制作|混音|演唱|录音)[:：]|^\s*$',
                        caseSensitive: false)
                    .hasMatch(text)) {
              continue;
            }

            lines.add(SyncedLine(
              timestamp: timestamp,
              text: text,
            ));
          }
          buffer.writeln(text);
        }
      } else {
        buffer.writeln(trimmed);
      }
    }

    if (lines.length > 1) {
      lines.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    }

    if (lines.isEmpty && buffer.isEmpty) return null;

    return Lyrics(
      syncedLines: lines.isNotEmpty ? lines : null,
      plainText: buffer.toString().trim(),
      source: 'kugou',
      isSynced: lines.isNotEmpty,
    );
  }
}

