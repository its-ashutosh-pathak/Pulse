import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/utils/thumbnail_utils.dart';
import '../data/api/music_api.dart';
import '../data/models/song.dart';
import 'auth_provider.dart';

class StatsState {
  final int totalMs;
  final int dailyAvgMinutes;
  final int lifetimeMs;
  final List<Map<String, dynamic>> topSongs;
  final List<Map<String, dynamic>> speedDialSongs;
  final List<Map<String, dynamic>> recentSongs;
  final List<Map<String, dynamic>> topArtists;
  final List<Map<String, dynamic>> forgottenFavorites;
  final bool loading;

  const StatsState({
    this.totalMs = 0,
    this.dailyAvgMinutes = 0,
    this.lifetimeMs = 0,
    this.topSongs = const [],
    this.speedDialSongs = const [],
    this.recentSongs = const [],
    this.topArtists = const [],
    this.forgottenFavorites = const [],
    this.loading = false,
  });

  StatsState copyWith({
    int? totalMs,
    int? dailyAvgMinutes,
    int? lifetimeMs,
    List<Map<String, dynamic>>? topSongs,
    List<Map<String, dynamic>>? speedDialSongs,
    List<Map<String, dynamic>>? recentSongs,
    List<Map<String, dynamic>>? topArtists,
    List<Map<String, dynamic>>? forgottenFavorites,
    bool? loading,
  }) {
    return StatsState(
      totalMs: totalMs ?? this.totalMs,
      dailyAvgMinutes: dailyAvgMinutes ?? this.dailyAvgMinutes,
      lifetimeMs: lifetimeMs ?? this.lifetimeMs,
      topSongs: topSongs ?? this.topSongs,
      speedDialSongs: speedDialSongs ?? this.speedDialSongs,
      recentSongs: recentSongs ?? this.recentSongs,
      topArtists: topArtists ?? this.topArtists,
      forgottenFavorites: forgottenFavorites ?? this.forgottenFavorites,
      loading: loading ?? this.loading,
    );
  }
}

class StatsNotifier extends Notifier<StatsState> {
  final _db = FirebaseFirestore.instance;
  DateTime? _lastLoaded;
  String? _lastTimeframe;
  StatsState? _baseState;
  int _accountDays = 1;
  bool _isBackfilling = false;

  static const _cacheTtl = Duration(minutes: 30);

  @override
  StatsState build() => const StatsState();

  /// Serialize maps safely for SharedPreferences (converting Firestore Timestamps to ms).
  dynamic _toJsonSafe(dynamic value) {
    if (value is Timestamp) return {'__tsMs': value.millisecondsSinceEpoch};
    if (value is Map) {
      return value.map((k, v) => MapEntry(k.toString(), _toJsonSafe(v)));
    }
    if (value is List) return value.map(_toJsonSafe).toList();
    return value;
  }

  /// Restore serialized maps (converting __tsMs back to Timestamp).
  dynamic _fromJsonSafe(dynamic value) {
    if (value is Map) {
      if (value.length == 1 && value.containsKey('__tsMs')) {
        return Timestamp.fromMillisecondsSinceEpoch((value['__tsMs'] as num).toInt());
      }
      return value.map((k, v) => MapEntry(k.toString(), _fromJsonSafe(v)));
    }
    if (value is List) return value.map(_fromJsonSafe).toList();
    return value;
  }

  Future<void> _saveStatsToCache(
    String uid,
    String timeframe,
    StatsState s, {
    bool preserveTimestamp = false,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final payload = {
        'totalMs': s.totalMs,
        'dailyAvgMinutes': s.dailyAvgMinutes,
        'lifetimeMs': s.lifetimeMs,
        'accountDays': _accountDays,
        'topSongs': _toJsonSafe(s.topSongs),
        'speedDialSongs': _toJsonSafe(s.speedDialSongs),
        'recentSongs': _toJsonSafe(s.recentSongs),
        'topArtists': _toJsonSafe(s.topArtists),
        'forgottenFavorites': _toJsonSafe(s.forgottenFavorites),
      };
      await prefs.setString('stats_cache_${uid}_$timeframe', jsonEncode(payload));
      if (!preserveTimestamp || !prefs.containsKey('stats_cache_ts_${uid}_$timeframe')) {
        await prefs.setInt('stats_cache_ts_${uid}_$timeframe', DateTime.now().millisecondsSinceEpoch);
      }
    } catch (e) {
      debugPrint('[Stats] Cache write error: $e');
    }
  }

  Future<bool> _tryHydrateFromCache(String uid, String timeframe) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final tsMs = prefs.getInt('stats_cache_ts_${uid}_$timeframe');
      if (tsMs == null) return false;
      final age = DateTime.now().millisecondsSinceEpoch - tsMs;
      if (age >= _cacheTtl.inMilliseconds) return false;

      final raw = prefs.getString('stats_cache_${uid}_$timeframe');
      if (raw == null || raw.isEmpty) return false;

      final decoded = _fromJsonSafe(jsonDecode(raw)) as Map<String, dynamic>;
      List<Map<String, dynamic>> castList(dynamic v) =>
          (v as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

      if (decoded['accountDays'] != null) {
        _accountDays = ((decoded['accountDays'] as num).toInt()).clamp(1, 100000);
      }
      final baseState = StatsState(
        totalMs: ((decoded['totalMs'] ?? 0) as num).toInt(),
        dailyAvgMinutes: ((decoded['dailyAvgMinutes'] ?? 0) as num).toInt(),
        lifetimeMs: ((decoded['lifetimeMs'] ?? 0) as num).toInt(),
        topSongs: castList(decoded['topSongs']),
        speedDialSongs: castList(decoded['speedDialSongs']),
        recentSongs: castList(decoded['recentSongs']),
        topArtists: castList(decoded['topArtists']),
        forgottenFavorites: castList(decoded['forgottenFavorites']),
        loading: false,
      );
      _baseState = baseState;
      _lastLoaded = DateTime.fromMillisecondsSinceEpoch(tsMs);
      _lastTimeframe = timeframe;
      state = _applyPendingBufferToState(prefs, uid, baseState, timeframe: timeframe);
      debugPrint('[Stats] Served from 30-min local cache ($timeframe, 0 reads)');
      return true;
    } catch (e) {
      debugPrint('[Stats] Cache read error: $e');
      return false;
    }
  }

  /// Overlays any un-flushed local playback buffer onto [base] so Profile stats
  /// and Recently Played stay 100% live across all timeframes with 0 Firestore reads.
  StatsState _applyPendingBufferToState(
    SharedPreferences prefs,
    String uid,
    StatsState base, {
    String? timeframe,
  }) {
    final raw = prefs.getString('pending_stats_buffer_$uid');
    if (raw == null || raw.isEmpty) return base;

    try {
      final buffer = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      final pendingLifeSec = ((buffer['lifetimeSeconds'] ?? 0) as num).toInt();
      final pendingDates = Map<String, dynamic>.from((buffer['dates'] ?? <String, dynamic>{}) as Map);
      final pendingSongs = Map<String, dynamic>.from((buffer['songs'] ?? <String, dynamic>{}) as Map);
      final pendingArtists = Map<String, dynamic>.from((buffer['artists'] ?? <String, dynamic>{}) as Map);

      final tf = timeframe ?? _lastTimeframe;
      int pendingPeriodSec = pendingLifeSec;
      if (tf != null && tf != 'lifetime' && pendingDates.isNotEmpty) {
        final days = {'day': 0, 'week': 7, 'month': 30, 'year': 365}[tf] ?? 7;
        final cutoff = DateTime.now().subtract(Duration(days: days)).toIso8601String().split('T')[0];
        pendingPeriodSec = 0;
        pendingDates.forEach((date, secVal) {
          if (date.compareTo(cutoff) >= 0) {
            pendingPeriodSec += (secVal as num).toInt();
          }
        });
      }

      List<Map<String, dynamic>> mergeSongs(List<Map<String, dynamic>> source) {
        final byId = <String, Map<String, dynamic>>{
          for (final s in source)
            if (s['videoId'] != null) s['videoId'] as String: Map<String, dynamic>.from(s),
        };
        pendingSongs.forEach((videoId, val) {
          final p = Map<String, dynamic>.from(val as Map);
          final cur = byId[videoId];
          final lastMs = ((p['lastPlayedMs'] ?? DateTime.now().millisecondsSinceEpoch) as num).toInt();
          final rawCover = (p['cover'] as String?) ?? '';
          final cover = rawCover.isNotEmpty
              ? rawCover
              : ((cur?['cover'] as String?) ?? (cur?['thumbnail'] as String?) ?? '');
          byId[videoId] = {
            ...?cur,
            'videoId': videoId,
            'title': p['title'] ?? cur?['title'] ?? '',
            'artist': p['artist'] ?? cur?['artist'] ?? '',
            'cover': cover,
            'thumbnail': cover,
            'totalSeconds': ((cur?['totalSeconds'] ?? 0) as num).toInt() +
                ((p['totalSeconds'] ?? 0) as num).toInt(),
            'playCount': ((cur?['playCount'] ?? 0) as num).toInt() +
                ((p['playCount'] ?? 0) as num).toInt(),
            'lastPlayedAt': Timestamp.fromMillisecondsSinceEpoch(lastMs),
          };
        });
        return byId.values.toList();
      }

      final mergedTop = mergeSongs(base.topSongs)
        ..sort((a, b) => ((b['playCount'] ?? 0) as num).compareTo((a['playCount'] ?? 0) as num));

      final mergedSpeedDial = mergeSongs(base.speedDialSongs)
        ..sort((a, b) => ((b['playCount'] ?? 0) as num).compareTo((a['playCount'] ?? 0) as num));

      final mergedRecent = mergeSongs(base.recentSongs)
        ..sort((a, b) {
          final aMs = a['lastPlayedAt'] is Timestamp
              ? (a['lastPlayedAt'] as Timestamp).millisecondsSinceEpoch
              : 0;
          final bMs = b['lastPlayedAt'] is Timestamp
              ? (b['lastPlayedAt'] as Timestamp).millisecondsSinceEpoch
              : 0;
          return bMs.compareTo(aMs);
        });

      final artistByKey = <String, Map<String, dynamic>>{
        for (final a in base.topArtists)
          ((a['artistKey'] ?? a['artist'] ?? '') as String): Map<String, dynamic>.from(a),
      };
      pendingArtists.forEach((key, val) {
        final p = Map<String, dynamic>.from(val as Map);
        final cur = artistByKey[key];
        final rawCover = (p['cover'] as String?) ?? '';
        final cover = rawCover.isNotEmpty
            ? rawCover
            : ((cur?['cover'] as String?) ?? (cur?['thumbnail'] as String?) ?? '');
        artistByKey[key] = {
          ...?cur,
          'artistKey': key,
          'artist': p['artist'] ?? cur?['artist'] ?? '',
          'cover': cover,
          'thumbnail': cover,
          'totalSeconds': ((cur?['totalSeconds'] ?? 0) as num).toInt() +
              ((p['totalSeconds'] ?? 0) as num).toInt(),
          'playCount': ((cur?['playCount'] ?? 0) as num).toInt() +
              ((p['playCount'] ?? 0) as num).toInt(),
        };
      });
      final mergedArtists = artistByKey.values.toList()
        ..sort((a, b) => ((b['totalSeconds'] ?? 0) as num).compareTo((a['totalSeconds'] ?? 0) as num));

      final filteredForgotten = base.forgottenFavorites
          .where((s) => !pendingSongs.containsKey(s['videoId']))
          .toList();

      final newLifetimeMs = base.lifetimeMs + (pendingLifeSec * 1000);
      final newDailyAvg = _accountDays > 0
          ? (newLifetimeMs / 60000 / _accountDays).round()
          : base.dailyAvgMinutes;

      return base.copyWith(
        totalMs: base.totalMs + (pendingPeriodSec * 1000),
        dailyAvgMinutes: newDailyAvg,
        lifetimeMs: newLifetimeMs,
        topSongs: mergedTop.take(18).toList(),
        speedDialSongs: mergedSpeedDial.take(18).toList(),
        recentSongs: mergedRecent.take(15).toList(),
        topArtists: mergedArtists.take(10).toList(),
        forgottenFavorites: filteredForgotten,
      );
    } catch (_) {
      return base;
    }
  }

  /// Promotes the current live [state] (which already includes the flushed buffer)
  /// to [_baseState] so subsequent local updates don't lose flushed plays.
  void onBufferFlushed() {
    if (_baseState != null) {
      _baseState = state;
    }
  }

  /// Updates live session stats & Recently Played immediately in memory (0 Firestore reads/writes).
  Future<void> recordLocalRecentPlay({
    required String videoId,
    required String title,
    required String artist,
    required String cover,
  }) async {
    final uid = ref.read(authProvider).user?.uid;
    if (uid == null) {
      final current = List<Map<String, dynamic>>.from(state.recentSongs);
      current.removeWhere((s) => s['videoId'] == videoId);
      current.insert(0, {
        'videoId': videoId,
        'title': title,
        'artist': artist,
        'cover': cover,
        'thumbnail': cover,
        'lastPlayedAt': Timestamp.now(),
      });
      state = state.copyWith(recentSongs: current.take(15).toList());
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    if (_baseState != null) {
      state = _applyPendingBufferToState(prefs, uid, _baseState!, timeframe: _lastTimeframe);
    } else if (_lastTimeframe != null) {
      final hydrated = await _tryHydrateFromCache(uid, _lastTimeframe!);
      if (!hydrated) {
        state = _applyPendingBufferToState(prefs, uid, const StatsState(), timeframe: _lastTimeframe);
      }
    } else {
      state = _applyPendingBufferToState(prefs, uid, const StatsState());
    }
  }

  Future<void> loadStats(String timeframe, {bool force = false}) async {
    final user = ref.read(authProvider).user;
    if (user == null) {
      debugPrint('[Stats] No user found — skipping stats load');
      return;
    }

    final uid = user.uid;

    // 1. Check 30-minute in-memory cache
    final isFresh = _lastLoaded != null &&
        _lastTimeframe == timeframe &&
        DateTime.now().difference(_lastLoaded!) < _cacheTtl;
    if (isFresh && !force && state.topSongs.isNotEmpty) return;

    // 2. Check 30-minute SharedPreferences cache (persists across app restarts)
    if (!force) {
      final hydrated = await _tryHydrateFromCache(uid, timeframe);
      if (hydrated) return;
    }

    // 3. Flush any pending buffered writes BEFORE reading fresh stats
    await ref.read(authProvider.notifier).flushPendingStats(uid);

    // Only show spinner on very first load (no existing data)
    if (state.topSongs.isEmpty && state.topArtists.isEmpty) {
      state = state.copyWith(loading: true);
    }

    debugPrint('[Stats] Loading stats from Firestore for uid=$uid timeframe=$timeframe');
    final days = {'day': 0, 'week': 7, 'month': 30, 'year': 365}[timeframe] ?? 7;
    final cutoffString = DateTime.now()
        .subtract(Duration(days: days))
        .toIso8601String()
        .split('T')[0];

    // Reuse user doc already fetched by AuthNotifier on startup when available (saves 1 read)
    Map<String, dynamic>? userData =
        force ? null : ref.read(authProvider.notifier).getCachedUserDoc(uid);
    if (userData == null) {
      try {
        final userDocSnap = await _db.collection('users').doc(uid).get();
        userData = userDocSnap.data();
      } catch (e) {
        debugPrint('[Stats] user doc error: $e');
      }
    }

    final isLifetime = timeframe == 'day';
    final cutoffTimestamp = Timestamp.fromDate(DateTime.now().subtract(Duration(days: days)));

    // Merged songStats limits:
    // - recentAndWindowSnap: ordered by lastPlayedAt desc (covers recent 15, Speed Dial 15d, and week/month/year top songs)
    // - allSongsSnap: ordered by playCount desc limit(200) (covers Forgotten Favorites and lifetime top songs)
    final int recentWindowLimit = timeframe == 'year' ? 1000 : timeframe == 'month' ? 300 : 150;
    final int artistFetchLimit = timeframe == 'year' ? 500 : timeframe == 'month' ? 150 : 75;

    final Future<QuerySnapshot<Map<String, dynamic>>?> artistStatsFuture = isLifetime
        ? _safeGet(
            _db.collection('users').doc(uid).collection('artistStats')
                .orderBy('totalSeconds', descending: true)
                .limit(10)
                .get(),
            'artistStats (lifetime)',
          )
        : _safeGet(
            _db.collection('users').doc(uid).collection('artistStats')
                .where('lastPlayedAt', isGreaterThanOrEqualTo: cutoffTimestamp)
                .orderBy('lastPlayedAt', descending: true)
                .limit(artistFetchLimit)
                .get(),
            'artistStats ($timeframe)',
          );

    // Fire only 4 parallel Firestore reads (down from 6) by reusing snapshots in memory.
    final results = await Future.wait([
      _safeGet(
        _db.collection('users').doc(uid).collection('listeningStats')
            .where('date', isGreaterThanOrEqualTo: cutoffString).get(),
        'listeningStats (period)',
      ),
      _safeGet(
        _db.collection('users').doc(uid).collection('songStats')
            .orderBy('lastPlayedAt', descending: true)
            .limit(recentWindowLimit)
            .get(),
        'recentAndWindowStats',
      ),
      _safeGet(
        _db.collection('users').doc(uid).collection('songStats')
            .orderBy('playCount', descending: true)
            .limit(200)
            .get(),
        'allSongStats (lifetime + forgotten)',
      ),
      artistStatsFuture,
    ]);

    final periodSnap          = results[0];
    final recentAndWindowSnap = results[1];
    final allSongsSnap        = results[2];
    final artistSnap          = results[3];

    debugPrint('[Stats] Results — period:${periodSnap?.docs.length ?? 'null'}, recentWindow:${recentAndWindowSnap?.docs.length ?? 'null'}, allSongs:${allSongsSnap?.docs.length ?? 'null'}, artists:${artistSnap?.docs.length ?? 'null'}');

    // Lifetime stats
    int lifetimeSeconds = 0;
    int accountDays = 1;

    if (userData != null && userData.containsKey('lifetimeTotalSeconds')) {
      lifetimeSeconds = ((userData['lifetimeTotalSeconds'] ?? 0) as num).toInt();
      final firstListened = userData['firstListenedDate'] as String?;
      if (firstListened != null) {
         accountDays = DateTime.now().difference(DateTime.parse(firstListened)).inDays + 1;
      } else if (userData['createdAt'] != null) {
         final created = (userData['createdAt'] as Timestamp).toDate();
         accountDays = DateTime.now().difference(created).inDays + 1;
      }
    } else {
      // Lazy backfill: compute from historical docs
      if (!_isBackfilling) {
        _isBackfilling = true;
        try {
          final lifeSnap = await _safeGet(
            _db.collection('users').doc(uid).collection('listeningStats').get(),
            'listeningStats (all)',
          );
          final List<String> allDates = [];
          if (lifeSnap != null) {
            for (final doc in lifeSnap.docs) {
              final d = doc.data();
              lifetimeSeconds += ((d['totalSeconds'] ?? 0) as num).toInt();
              if (d['date'] != null) allDates.add(d['date'] as String);
            }
          }
          if (allDates.length >= 2) {
            allDates.sort();
            accountDays = DateTime.parse(allDates.last).difference(DateTime.parse(allDates.first)).inDays + 1;
          }
          
          // Save backfill back to root doc
          try {
            final firstListenedDate = allDates.isNotEmpty ? allDates.first : DateTime.now().toIso8601String().split('T')[0];
            await _db.collection('users').doc(uid).set({
              'lifetimeTotalSeconds': lifetimeSeconds,
              'firstListenedDate': firstListenedDate,
            }, SetOptions(merge: true));
            ref.read(authProvider.notifier).updateCachedUserDoc(uid, {
              'lifetimeTotalSeconds': lifetimeSeconds,
              'firstListenedDate': firstListenedDate,
            });
          } catch (e) {
            debugPrint('[Stats] Backfill save error: $e');
          }
        } finally {
          _isBackfilling = false;
        }
      }
    }

    _accountDays = accountDays > 0 ? accountDays : 1;
    final dailyAvgMinutes = accountDays > 0
        ? (lifetimeSeconds / 60 / accountDays).round()
        : 0;

    // Period stats
    int periodSeconds = timeframe == 'lifetime' ? lifetimeSeconds : 0;
    if (timeframe != 'lifetime' && periodSnap != null) {
      for (final doc in periodSnap.docs) {
        periodSeconds += ((doc.data()['totalSeconds'] ?? 0) as num).toInt();
      }
    }

    // Map recentWindowDocs once for recentSongs, speedDialSongs, and timeframe topSongs
    final recentWindowMaps = recentAndWindowSnap?.docs.map((d) {
      final data = Map<String, dynamic>.from(d.data());
      data['thumbnail'] ??= data['cover'] ?? '';
      return data;
    }).toList() ?? [];

    final allSongDocs = allSongsSnap?.docs ?? [];
    final allSongMaps = allSongDocs.map((d) {
      final data = Map<String, dynamic>.from(d.data());
      data['thumbnail'] ??= data['cover'] ?? '';
      return data;
    }).toList();

    DateTime? extractLastPlayed(Map<String, dynamic> s) {
      final raw = s['lastPlayedAt'];
      if (raw is Timestamp) return raw.toDate();
      return null;
    }

    // Map top songs — exact same sorting/filtering logic as before
    final List<Map<String, dynamic>> topSongsUnsorted;
    if (isLifetime) {
      topSongsUnsorted = List<Map<String, dynamic>>.from(allSongMaps);
    } else {
      final cutoffDt = cutoffTimestamp.toDate();
      topSongsUnsorted = recentWindowMaps.where((s) {
        final lp = extractLastPlayed(s);
        return lp != null && !lp.isBefore(cutoffDt);
      }).toList();
    }
    topSongsUnsorted.sort((a, b) => ((b['playCount'] ?? 0) as num).compareTo((a['playCount'] ?? 0) as num));
    final topSongs = topSongsUnsorted.take(18).toList();

    // Map Speed Dial songs (ALWAYS top songs of last 15 days)
    final fifteenDaysAgoDt = DateTime.now().subtract(const Duration(days: 15));
    final speedDialList = recentWindowMaps.where((s) {
      final lp = extractLastPlayed(s);
      return lp != null && !lp.isBefore(fifteenDaysAgoDt);
    }).toList();
    speedDialList.sort((a, b) => ((b['playCount'] ?? 0) as num).compareTo((a['playCount'] ?? 0) as num));
    final speedDialSongs = speedDialList.take(18).toList();

    // Map recent songs (top 15 ordered by lastPlayedAt desc)
    final recentSongsList = recentWindowMaps.take(15).toList();

    // Map top artists — ensure 'thumbnail' and 'artistKey' exist for UI & buffer merge
    final topArtistsUnsorted = artistSnap?.docs.map((d) {
      final data = Map<String, dynamic>.from(d.data());
      data['thumbnail'] ??= data['cover'] ?? '';
      data['artistKey'] ??= d.id;
      return data;
    }).toList() ?? [];

    topArtistsUnsorted.sort((a, b) =>
        ((b['totalSeconds'] ?? 0) as num).compareTo((a['totalSeconds'] ?? 0) as num));
    final topArtists = topArtistsUnsorted.take(10).toList();

    // ── Forgotten Favourites ───────────────────────────────────────────────
    // A song is a "forgotten favourite" if:
    //   1. It hasn't been played in the last 30 days
    //   2. Its play count is above the user's personal average
    // Fallback: if fewer than 15 qualify, relax the recency window to 15 days.
    final List<Map<String, dynamic>> forgottenFavorites;
    if (allSongMaps.isNotEmpty) {
      // Compute the user's average play count across all their songs
      final totalPlayCount = allSongMaps.fold<num>(
        0, (acc, s) => acc + ((s['playCount'] ?? 0) as num));
      final avgPlayCount = totalPlayCount / allSongMaps.length;

      final thirtyDaysAgo = DateTime.now().subtract(const Duration(days: 30));
      final fifteenDaysAgo = DateTime.now().subtract(const Duration(days: 15));

      // Primary: above average + not played in 30 days
      var forgotten = allSongMaps.where((s) {
        final lp = extractLastPlayed(s);
        final count = (s['playCount'] ?? 0) as num;
        return lp != null && lp.isBefore(thirtyDaysAgo) && count >= avgPlayCount;
      }).toList();

      // Fallback: relax to 15 days if we don't have enough
      if (forgotten.length < 15) {
        forgotten = allSongMaps.where((s) {
          final lp = extractLastPlayed(s);
          final count = (s['playCount'] ?? 0) as num;
          return lp != null && lp.isBefore(fifteenDaysAgo) && count >= avgPlayCount;
        }).toList();
      }

      // Sort by play count descending, take top 15
      forgotten.sort((a, b) =>
          ((b['playCount'] ?? 0) as num).compareTo((a['playCount'] ?? 0) as num));
      forgottenFavorites = forgotten.take(15).toList();
    } else {
      forgottenFavorites = [];
    }

    _lastLoaded = DateTime.now();
    _lastTimeframe = timeframe;

    final fetchedState = StatsState(
      totalMs: periodSeconds * 1000,
      dailyAvgMinutes: dailyAvgMinutes,
      lifetimeMs: lifetimeSeconds * 1000,
      topSongs: topSongs,
      speedDialSongs: speedDialSongs,
      recentSongs: recentSongsList,
      topArtists: topArtists,
      forgottenFavorites: forgottenFavorites,
      loading: false,
    );

    _baseState = fetchedState;
    await _saveStatsToCache(uid, timeframe, fetchedState);
    final prefs = await SharedPreferences.getInstance();
    state = _applyPendingBufferToState(prefs, uid, fetchedState, timeframe: timeframe);

    // Kick off async enrichment of artists & repair of any letterboxed recent covers
    _enrichArtists(state.topArtists, timeframe, uid);
    _repairRecentCovers(uid, state.recentSongs, timeframe);
  }

  Future<void> _repairRecentCovers(
    String uid,
    List<Map<String, dynamic>> recentSongs,
    String timeframe,
  ) async {
    if (recentSongs.isEmpty) return;

    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('pulse_remote_thumbs');
      final thumbCache = raw != null && raw.isNotEmpty
          ? Map<String, dynamic>.from(jsonDecode(raw) as Map)
          : <String, dynamic>{};

      final musicApi = MusicApi();
      final updatedRecent =
          recentSongs.map((e) => Map<String, dynamic>.from(e)).toList();
      bool changed = false;
      bool cacheModified = false;

      for (int i = 0; i < updatedRecent.length; i++) {
        final item = updatedRecent[i];
        final videoId = item['videoId']?.toString() ?? '';
        final currentThumb = (item['thumbnail'] ?? item['cover'] ?? '').toString();
        if (videoId.isEmpty || !currentThumb.contains('ytimg.com/vi/')) continue;

        String? cleanThumb = thumbCache[videoId]?.toString();
        if (cleanThumb == null ||
            !cleanThumb.startsWith('http') ||
            cleanThumb.contains('ytimg.com/vi/')) {
          cleanThumb = null;
          final title = item['title']?.toString() ?? '';
          final artist = item['artist']?.toString() ?? '';
          final query = '$title $artist'.trim();
          if (query.isEmpty) continue;

          try {
            final results = await musicApi.searchSongs(query);
            Song? match;
            for (final s in results) {
              if (s.videoId == videoId &&
                  s.thumbnail.startsWith('http') &&
                  !s.thumbnail.contains('ytimg.com/vi/')) {
                match = s;
                break;
              }
            }
            match ??= results.cast<Song?>().firstWhere(
                  (s) =>
                      s != null &&
                      s.thumbnail.startsWith('http') &&
                      !s.thumbnail.contains('ytimg.com/vi/'),
                  orElse: () => null,
                );
            if (match != null) {
              cleanThumb = ThumbnailUtils.getHighRes(match.thumbnail, size: 500);
              thumbCache[videoId] = cleanThumb;
              cacheModified = true;
            }
          } catch (_) {}
        }

        if (cleanThumb != null &&
            cleanThumb.startsWith('http') &&
            !cleanThumb.contains('ytimg.com/vi/')) {
          item['thumbnail'] = cleanThumb;
          item['cover'] = cleanThumb;
          changed = true;
          try {
            await _db
                .collection('users')
                .doc(uid)
                .collection('songStats')
                .doc(videoId)
                .set({'cover': cleanThumb}, SetOptions(merge: true));
          } catch (_) {}
        }
      }

      if (cacheModified) {
        await prefs.setString('pulse_remote_thumbs', jsonEncode(thumbCache));
      }

      if (changed) {
        final fixedSpeedDial = state.speedDialSongs.map((e) {
          final copy = Map<String, dynamic>.from(e);
          final vid = copy['videoId']?.toString() ?? '';
          final fixed = thumbCache[vid]?.toString();
          if (fixed != null &&
              fixed.startsWith('http') &&
              !fixed.contains('ytimg.com/vi/')) {
            copy['thumbnail'] = fixed;
            copy['cover'] = fixed;
          }
          return copy;
        }).toList();

        state = state.copyWith(
          recentSongs: updatedRecent,
          speedDialSongs: fixedSpeedDial,
        );
        if (_lastTimeframe == timeframe && _baseState != null) {
          _baseState = _baseState!.copyWith(
            recentSongs: updatedRecent,
            speedDialSongs: fixedSpeedDial,
          );
          await _saveStatsToCache(uid, timeframe, _baseState!, preserveTimestamp: true);
        }
      }
    } catch (_) {}
  }

  Future<void> _enrichArtists(List<Map<String, dynamic>> artists, String timeframe, String uid) async {
    if (artists.isEmpty) return;
    
    final musicApi = MusicApi();
    final prefs = await SharedPreferences.getInstance();
    final enriched = List<Map<String, dynamic>>.from(artists);
    bool changed = false;

    for (int i = 0; i < enriched.length; i++) {
      if (_lastTimeframe != timeframe) return; // User switched timeframe
      
      final a = enriched[i];
      final name = a['artist'] ?? a['name'] ?? '';
      if (name.isEmpty || name == 'Unknown') continue;

      final cacheKey = 'pulse_artist_v5_${name.toLowerCase().replaceAll(RegExp(r'\s+'), '_')}';
      
      final cachedThumb = prefs.getString('${cacheKey}_thumb');
      final cachedId = prefs.getString('${cacheKey}_id');
      
      if (cachedThumb != null && cachedId != null) {
        if (a['thumbnail'] != cachedThumb || a['browseId'] != cachedId) {
          a['thumbnail'] = cachedThumb;
          a['browseId'] = cachedId;
          changed = true;
        }
        continue;
      }

      try {
        if (i > 0) await Future.delayed(const Duration(milliseconds: 650));
        if (_lastTimeframe != timeframe) return;
        
        final bid = await musicApi.resolveArtist(name);
        if (bid != null) {
          a['browseId'] = bid;
          final artistInfo = await musicApi.getArtist(bid);
          if (artistInfo.thumbnail.isNotEmpty) {
            a['thumbnail'] = artistInfo.thumbnail;
            await prefs.setString('${cacheKey}_thumb', artistInfo.thumbnail);
            await prefs.setString('${cacheKey}_id', bid);
            changed = true;
          }
        }
      } catch (e) {
        // Ignore errors, use whatever we had
      }
      
      if (changed && _lastTimeframe == timeframe) {
        final updatedArtists = List<Map<String, dynamic>>.from(enriched);
        state = state.copyWith(topArtists: updatedArtists);
        if (_baseState != null) {
          _baseState = _baseState!.copyWith(topArtists: updatedArtists);
          await _saveStatsToCache(uid, timeframe, _baseState!, preserveTimestamp: true);
        }
      }
    }
  }

  /// Runs a Firestore get() and returns null instead of throwing.
  Future<QuerySnapshot<Map<String, dynamic>>?> _safeGet(
      Future<QuerySnapshot<Map<String, dynamic>>> future, String label) async {
    try {
      return await future;
    } catch (e) {
      // ignore: avoid_print
      debugPrint('[Stats] Query error ($label): $e');
      return null;
    }
  }
}

final statsProvider = NotifierProvider<StatsNotifier, StatsState>(
  StatsNotifier.new,
);

