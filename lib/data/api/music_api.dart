import 'package:flutter/foundation.dart';
import '../models/song.dart';
import '../models/home_section.dart';
import '../models/artist.dart';
import '../models/playlist.dart';
import '../models/lyrics.dart';
import '../local/download_db.dart';
import '../../services/ytmusic_api.dart';
import '../../services/stream_extractor.dart';
import '../../services/ytmusic_parser.dart';
import '../../services/kugou_lyrics_service.dart';
import 'package:dio/dio.dart';
import 'dart:async';

/// Music API service — now acts as a bridge to the client-side YtMusicApi.
class MusicApi {
  final YtMusicApi _api = YtMusicApi();
  final KugouLyricsService _kugouLyrics = KugouLyricsService();
  final Dio _lrclibDio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 15),
  ));

  static bool _isFetchingLyrics = false;
  static final List<Completer<void>> _lyricsQueue = [];

  Future<void> _acquireLyricsLock() async {
    if (!_isFetchingLyrics) {
      _isFetchingLyrics = true;
      return;
    }
    final completer = Completer<void>();
    _lyricsQueue.add(completer);
    await completer.future;
  }

  void _releaseLyricsLock() {
    if (_lyricsQueue.isNotEmpty) {
      final next = _lyricsQueue.removeAt(0);
      next.complete();
    } else {
      _isFetchingLyrics = false;
    }
  }

  /// Get home feed sections.
  Future<List<HomeSection>> getHome() async {
    return _api.getHome();
  }

  /// Search YouTube Music.
  /// [type]: 'songs' | 'albums' | 'playlists' | 'artists' | 'all'
  Future<Map<String, dynamic>> searchAll(String query) async {
    final results = await Future.wait([
      _api.search(query, type: 'song'),
      _api.search(query, type: 'album'),
      _api.search(query, type: 'playlist'),
      _api.search(query, type: 'artist'),
    ]);
    return {
      'songs': results[0],
      'albums': results[1],
      'playlists': results[2],
      'artists': results[3],
    };
  }

  /// Search songs only.
  Future<List<Song>> searchSongs(String query) async {
    return _api.search(query, type: 'song');
  }

  /// Get autocomplete suggestions.
  Future<List<String>> getSuggestions(String query) async {
    return _api.getSearchSuggestions(query);
  }

  /// Get artist page.
  Future<Artist> getArtist(String browseId) async {
    return _api.getArtist(browseId);
  }

  /// Resolve artist name to browseId.
  Future<String?> resolveArtist(String name) async {
    final results = await _api.search(name, type: 'artist');
    if (results.isNotEmpty) return results.first.browseId;
    return null;
  }

  /// Resolve album name to browseId.
  Future<String?> resolveAlbum(String name) async {
    final results = await _api.search(name, type: 'album');
    if (results.isNotEmpty) return results.first.browseId;
    return null;
  }

  /// Get a YT Music playlist/album.
  /// If full=true, fetches up to 1000 songs using pagination continuations.
  Future<Playlist> getPlaylist(String id, {bool full = false}) async {
    if (!full) return _api.getPlaylist(id);

    try {
      final rawBrowse = await _api.getRawBrowse(id);
      Playlist playlist = YtMusicParser.parsePlaylist(rawBrowse, id);
      String? continuation = YtMusicParser.extractPlaylistContinuation(rawBrowse);
      int maxPages = 10; // Cap at 1000 songs (100 per page)
      
      while (continuation != null && maxPages > 0) {
        final contData = await _api.getRawContinuation(continuation);
        final contPlaylist = YtMusicParser.parsePlaylist(contData, id);
        
        if (contPlaylist.songs.isEmpty) break;
        
        final combinedSongs = List<Song>.from(playlist.songs)..addAll(contPlaylist.songs);
        playlist = playlist.copyWith(songs: combinedSongs);
        
        continuation = YtMusicParser.extractPlaylistContinuation(contData);
        maxPages--;
      }
      return playlist;
    } catch (e) {
      debugPrint('Error fetching full playlist: $e');
      // Fallback
      return _api.getPlaylist(id);
    }
  }

  /// Get raw stream URL asynchronously using client-side extraction.
  Future<String> extractStreamUrl(String videoId) async {
    return StreamExtractor.getAudioStreamUrl(videoId);
  }

  /// Legacy interface, now throws as URLs must be extracted asynchronously.
  String getStreamUrl(String videoId, {List<String> nextIds = const []}) {
    throw UnimplementedError('Streaming is now direct-to-client asynchronously. Use extractStreamUrl(videoId).');
  }

  /// Get lyrics using a multi-tier fallback hierarchy:
  /// 1. SQLite Local Cache (Instant)
  /// 2. LRCLIB (Clean Pristine Synced Lyrics)
  /// 3. Kugou (Massive Synced Lyrics Catalog)
  /// 4. YouTube Music InnerTube (100% accurate official plain lyrics via videoId)
  /// 5. LRCLIB Plain Text Fallback
  Future<Lyrics?> getLyricsBySong(Song song) async {
    try {
      // 1. Check local cache first
      final cached = await DownloadDb.instance.getCachedLyrics(song.videoId);
      if (cached != null) {
        return Lyrics.fromJson(cached);
      }

      await _acquireLyricsLock();
      try {
        final cleanTitle = song.title
            .replaceAll(
              RegExp(
                r'\s*[\(\[](official|music video|lyric|audio|video|feat\.|ft\.).*?[\)\]]',
                caseSensitive: false,
              ),
              '',
            )
            .trim();

        Lyrics? plainLrcFallback;

        // ── Priority 1: LRCLIB (Synced) ──
        final lrcResult = await _fetchFromLrclib(cleanTitle, song.artist, song.duration);
        if (lrcResult != null) {
          if (lrcResult.isSynced) {
            await DownloadDb.instance.cacheLyrics(song.videoId, lrcResult.toJson());
            return lrcResult;
          }
          plainLrcFallback = lrcResult;
        }

        // ── Priority 2: Kugou (Synced) ──
        final kugouResult = await _kugouLyrics.getLyrics(
          cleanTitle,
          song.artist,
          duration: song.duration,
        );
        if (kugouResult != null && kugouResult.isSynced) {
          await DownloadDb.instance.cacheLyrics(song.videoId, kugouResult.toJson());
          return kugouResult;
        }

        // ── Priority 3: YouTube Music Official Plain Lyrics (via videoId) ──
        final ytPlain = await _api.getLyrics(song.videoId);
        if (ytPlain != null && ytPlain.trim().isNotEmpty) {
          final ytLyrics = Lyrics(
            plainText: ytPlain.trim(),
            source: 'youtube_music',
            isSynced: false,
          );
          await DownloadDb.instance.cacheLyrics(song.videoId, ytLyrics.toJson());
          return ytLyrics;
        }

        // ── Priority 4: LRCLIB Plain Text Fallback ──
        if (plainLrcFallback != null) {
          await DownloadDb.instance.cacheLyrics(song.videoId, plainLrcFallback.toJson());
          return plainLrcFallback;
        }

        // ── Priority 5: Kugou Plain Text Fallback (if any) ──
        if (kugouResult != null &&
            kugouResult.plainText != null &&
            kugouResult.plainText!.isNotEmpty) {
          await DownloadDb.instance.cacheLyrics(song.videoId, kugouResult.toJson());
          return kugouResult;
        }

        return null;
      } finally {
        _releaseLyricsLock();
      }
    } catch (_) {
      return null;
    }
  }

  /// Helper to fetch and parse lyrics from LRCLIB.
  Future<Lyrics?> _fetchFromLrclib(String cleanTitle, String artist, int duration) async {
    try {
      await Future.delayed(const Duration(milliseconds: 500));

      final trackName = Uri.encodeComponent(cleanTitle);
      final artistName = Uri.encodeComponent(artist);
      final q = Uri.encodeComponent('$cleanTitle $artist');

      // 1. Try exact match first
      String url = 'https://lrclib.net/api/get?track_name=$trackName&artist_name=$artistName';
      if (duration > 0) url += '&duration=$duration';

      final res = await _lrclibDio.get(
        url,
        options: Options(
          headers: {'User-Agent': 'Pulse Music App v1.0'},
          validateStatus: (status) => status != null && status < 500,
        ),
      );

      if (res.statusCode == 200 && res.data is Map<String, dynamic>) {
        final parsed = _parseLrclibData(res.data as Map<String, dynamic>);
        if (parsed != null) return parsed;
      }

      // 2. Fallback to search endpoint
      final searchRes = await _lrclibDio.get(
        'https://lrclib.net/api/search?q=$q',
        options: Options(
          headers: {'User-Agent': 'Pulse Music App v1.0'},
          validateStatus: (status) => status != null && status < 500,
        ),
      );

      if (searchRes.statusCode == 200 &&
          searchRes.data is List &&
          (searchRes.data as List).isNotEmpty) {
        final first = (searchRes.data as List).first as Map<String, dynamic>;
        return _parseLrclibData(first);
      }
    } catch (_) {}
    return null;
  }

  Lyrics? _parseLrclibData(Map<String, dynamic> data) {
    final syncedLyrics = data['syncedLyrics'] as String?;
    final plainLyrics = data['plainLyrics'] as String?;

    if (syncedLyrics != null && syncedLyrics.isNotEmpty) {
      final lines = <SyncedLine>[];
      for (final line in syncedLyrics.split('\n')) {
        final match = RegExp(r'\[(\d+):(\d+\.?\d*)\]\s*(.*)').firstMatch(line);
        if (match != null) {
          final minutes = int.tryParse(match.group(1)!);
          final seconds = double.tryParse(match.group(2)!);
          if (minutes == null || seconds == null) continue;
          final text = match.group(3) ?? '';
          lines.add(SyncedLine(
            timestamp: minutes * 60.0 + seconds,
            text: text,
          ));
        }
      }
      if (lines.isNotEmpty) {
        return Lyrics(
          syncedLines: lines,
          plainText: plainLyrics,
          source: 'lrclib',
          isSynced: true,
        );
      }
    }

    if (plainLyrics != null && plainLyrics.isNotEmpty) {
      return Lyrics(
        plainText: plainLyrics,
        source: 'lrclib',
        isSynced: false,
      );
    }
    return null;
  }

  /// Get watch-next / radio queue.
  Future<List<Song>> getWatchNext(String videoId) async {
    return _api.getWatchNext(videoId);
  }

  /// Get recommendations.
  Future<List<Song>> getRecommendations(String videoId) async {
    return _api.getWatchNext(videoId); // Fallback to watchNext for recommendations
  }

  /// Search for an album by query.
  Future<String?> searchAlbum(String query) async {
    final results = await _api.search(query, type: 'album');
    if (results.isNotEmpty) return results.first.browseId;
    return null;
  }
}

