import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:desktop_webview_auth/desktop_webview_auth.dart';
import 'package:desktop_webview_auth/google.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'settings_provider.dart';
import 'stats_provider.dart';
import 'package:flutter/material.dart';
import '../core/constants/app_constants.dart';

// ── Auth State ──────────────────────────────────────────────────────────────
final unreadBadgeTimeProvider = StateProvider<int>((ref) => 0);

final adminUnreadCountProvider = StreamProvider.autoDispose<int>((ref) {
  return FirebaseFirestore.instance
      .collection('support_channels')
      .where('unreadByAdmin', isEqualTo: true)
      .snapshots()
      .map((snap) => snap.docs.length);
});

final userUnreadCountProvider =
    StreamProvider.autoDispose.family<int, ({String userId, int sinceMs})>((ref, args) {
  final effectiveSince = args.sinceMs > 0
      ? args.sinceMs
      : DateTime.now().subtract(const Duration(days: 7)).millisecondsSinceEpoch;
  return FirebaseFirestore.instance
      .collection('support_messages')
      .where(
        Filter.or(
          Filter('userId', isEqualTo: args.userId),
          Filter('isAnnouncement', isEqualTo: true),
        ),
      )
      .where(
        'timestamp',
        isGreaterThan: Timestamp.fromMillisecondsSinceEpoch(effectiveSince),
      )
      .orderBy('timestamp', descending: false)
      .snapshots()
      .map((snap) {
        int count = 0;
        for (final doc in snap.docs) {
          if (doc.data()['senderId'] != args.userId) count++;
        }
        return count;
      });
});

class AuthState {
  final User? user;
  final String? displayName;
  final String? photoURL;
  final bool loading;

  const AuthState({
    this.user,
    this.displayName,
    this.photoURL,
    this.loading = true,
  });

  AuthState copyWith({
    User? user,
    String? displayName,
    String? photoURL,
    bool? loading,
  }) {
    return AuthState(
      user: user ?? this.user,
      displayName: displayName ?? this.displayName,
      photoURL: photoURL ?? this.photoURL,
      loading: loading ?? this.loading,
    );
  }

  bool get isLoggedIn => user != null;
  bool get isAdmin => isLoggedIn && user?.email == kAdminEmail;
  String get initials {
    final name = displayName ?? user?.displayName ?? 'P';
    return name
        .split(' ')
        .where((w) => w.isNotEmpty)
        .map((w) => w[0])
        .take(2)
        .join()
        .toUpperCase();
  }
}

// ── Auth Provider ───────────────────────────────────────────────────────────

/// Port of AuthContext.jsx — handles Firebase auth + Firestore profile sync.
class AuthNotifier extends Notifier<AuthState> {
  StreamSubscription<User?>? _authSub;
  final _auth = FirebaseAuth.instance;
  final _db = FirebaseFirestore.instance;
  final _googleSignIn = GoogleSignIn();
  Map<String, dynamic>? _cachedUserDocData;
  String? _cachedUserDocUid;

  Map<String, dynamic>? getCachedUserDoc(String uid) =>
      _cachedUserDocUid == uid ? _cachedUserDocData : null;

  void updateCachedUserDoc(String uid, Map<String, dynamic> patch) {
    if (_cachedUserDocUid == uid && _cachedUserDocData != null) {
      _cachedUserDocData = {..._cachedUserDocData!, ...patch};
    }
  }

  @override
  AuthState build() {
    // Listen to auth state changes (matches onAuthStateChanged in React)
    _authSub?.cancel();
    _authSub = _auth.authStateChanges().listen(_onAuthChanged);

    // Cancel subscription when provider is disposed
    ref.onDispose(() => _authSub?.cancel());

    return const AuthState(loading: true);
  }

  Future<void> _onAuthChanged(User? firebaseUser) async {
    if (firebaseUser == null) {
      state = const AuthState(user: null, loading: false);
      return;
    }

    String? displayName = firebaseUser.displayName;
    String? photoURL = firebaseUser.photoURL;

    // 1. INSTANT LOCAL CACHE LOAD
    try {
      final prefs = await SharedPreferences.getInstance();
      final cachedName = prefs.getString('cached_displayName_${firebaseUser.uid}');
      final cachedPhoto = prefs.getString('cached_photoURL_${firebaseUser.uid}');
      final cachedColor = prefs.getInt('cached_accentColor_${firebaseUser.uid}');

      if (cachedName != null) displayName = cachedName;
      if (cachedPhoto != null) photoURL = cachedPhoto;
      if (cachedColor != null) {
        ref.read(settingsProvider.notifier).setAccentColor(Color(cachedColor), syncToFirestore: false);
      }
    } catch (e) {
      debugPrint('[Auth] Cache read error: $e');
    }

    // Instantly update state so UI renders immediately
    state = AuthState(
      user: firebaseUser,
      displayName: displayName ?? 'Pulse User',
      photoURL: (photoURL == null || photoURL.isEmpty) ? 'assets/avatars/4.jpeg' : photoURL,
      loading: false,
    );

    // 2. BACKGROUND FIRESTORE SYNC
    // Flush any pending local playback stats first, then sync profile
    _syncFirestoreProfile(firebaseUser, displayName, photoURL);
  }

  Future<void> _syncFirestoreProfile(User firebaseUser, String? currentName, String? currentPhoto) async {
    String? displayName = currentName;
    String? photoURL = currentPhoto;

    await flushPendingStats(firebaseUser.uid);

    try {
      final docRef = _db.collection('users').doc(firebaseUser.uid);
      final snap = await docRef.get(const GetOptions(source: Source.serverAndCache));

      if (!snap.exists) {
        await docRef.set({
          'uid': firebaseUser.uid,
          'displayName': firebaseUser.displayName ?? 'Pulse User',
          'email': firebaseUser.email,
          'photoURL': firebaseUser.photoURL,
          'createdAt': FieldValue.serverTimestamp(),
        });
      } else {
        final data = snap.data()!;
        _cachedUserDocUid = firebaseUser.uid;
        _cachedUserDocData = data;
        
        // Repair missing fields for affected users & fix race condition
        bool needsRepair = false;
        final repairUpdates = <String, dynamic>{};

        if (data['email'] == null && firebaseUser.email != null) {
          repairUpdates['email'] = firebaseUser.email;
          needsRepair = true;
        }
        if (data['uid'] == null) {
          repairUpdates['uid'] = firebaseUser.uid;
          needsRepair = true;
        }
        if (data['createdAt'] == null) {
          repairUpdates['createdAt'] = FieldValue.serverTimestamp();
          needsRepair = true;
        }
        if (data['photoURL'] == null && firebaseUser.photoURL != null) {
          repairUpdates['photoURL'] = firebaseUser.photoURL;
          needsRepair = true;
        }

        // Cleanup old settings fields from the root document
        // Includes old field names from previous app versions
        final ghostFields = [
          // Current name variants
          'accentColorInt',
          'crossfadeDuration',
          'equalizerEnabled',
          'equalizerPreset',
          'equalizerGains',
          'dataSaverMode',
          'streamingQuality',
          'downloadQuality',
          // Old field names from previous versions
          'eqEnabled',
          'eqPreset',
          'eqCustomGains',
          'eqGains',
          'crossfade',
          'crossfadeSeconds',
          'accentColor',
          'dataSaver',
        ];
        
        for (final field in ghostFields) {
          if (data.containsKey(field)) {
            repairUpdates[field] = FieldValue.delete();
            needsRepair = true;
          }
        }

        if (needsRepair) {
          await docRef.update(repairUpdates);
        }

        // Prefer Firestore profile data over Firebase Auth data
        if (data['displayName'] != null) displayName = data['displayName'];
        if (data['photoURL'] != null) photoURL = data['photoURL'];
        
        final prefs = await SharedPreferences.getInstance();
        if (displayName != null) prefs.setString('cached_displayName_${firebaseUser.uid}', displayName);
        if (photoURL != null) prefs.setString('cached_photoURL_${firebaseUser.uid}', photoURL);
      }

      // Fetch user settings from subcollection (cache-first after initial sync)
      try {
        final prefs = await SharedPreferences.getInstance();
        final hasLocalSettings = prefs.getBool('settings_synced_${firebaseUser.uid}') ?? false;

        DocumentSnapshot<Map<String, dynamic>> settingsSnap = await _db
            .collection('users')
            .doc(firebaseUser.uid)
            .collection('settings')
            .doc('preferences')
            .get(const GetOptions(source: Source.serverAndCache));

        // Migration fallback 1: the recent typo 'preference'
        if (!settingsSnap.exists && !hasLocalSettings) {
          settingsSnap = await _db
              .collection('users')
              .doc(firebaseUser.uid)
              .collection('settings')
              .doc('preference')
              .get(const GetOptions(source: Source.serverAndCache));
        }

        // Migration fallback 2: the very old 'settings_preference/app_settings'
        if (!settingsSnap.exists && !hasLocalSettings) {
          settingsSnap = await _db
              .collection('users')
              .doc(firebaseUser.uid)
              .collection('settings_preference')
              .doc('app_settings')
              .get(const GetOptions(source: Source.serverAndCache));
        }

        if (settingsSnap.exists && settingsSnap.data() != null) {
          await prefs.setBool('settings_synced_${firebaseUser.uid}', true);
          // updateFromBackend sets _firestoreLoaded=true and persists everything
          ref.read(settingsProvider.notifier).updateFromBackend(settingsSnap.data()!);

          // One-time migration: clean up the legacy string-format accentColor field
          // that shouldn't live in the settings doc.
          final settingsData = settingsSnap.data()!;
          if (settingsData.containsKey('accentColor')) {
            _db
                .collection('users')
                .doc(firebaseUser.uid)
                .collection('settings')
                .doc('preferences')
                .update({'accentColor': FieldValue.delete()})
                .catchError((_) {});
          }
        } else {
          // No settings found anywhere (new user).
          // Mark synced so future launches don't re-run legacy migration fallbacks,
          // and mark firestore as loaded so default local settings can push safely.
          await prefs.setBool('settings_synced_${firebaseUser.uid}', true);
          ref.read(settingsProvider.notifier).markFirestoreLoaded();
        }
      } catch (e) {
        debugPrint('[Auth] Firestore settings sync error: $e');
        // Firestore fetch failed — fall back to disk so the user still sees
        // their locally cached settings instead of the in-memory defaults.
        ref.read(settingsProvider.notifier).loadFromDiskFallback();
      }
    } catch (e) {
      // Firestore sync failed — ignore silently in background
      debugPrint('[Auth] Firestore sync error: $e');
    }

    // Update state again if background sync found new data
    state = AuthState(
      user: firebaseUser,
      displayName: displayName ?? 'Pulse User',
      photoURL: (photoURL == null || photoURL.isEmpty) ? 'assets/avatars/4.jpeg' : photoURL,
      loading: false,
    );

    // Track cold launch — the lifecycle observer only fires on state *changes*,
    // so it misses the very first app open. This covers that gap.
    updateLastActive();
  }

  // ── Google Sign-In ──
  Future<void> loginWithGoogle() async {
    if (!kIsWeb && (Platform.isWindows || Platform.isLinux)) {
      final googleSignInArgs = GoogleSignInArgs(
        clientId: 'TODO_YOUR_DESKTOP_CLIENT_ID', // Create a Desktop OAuth Client ID in Google Cloud Console
        redirectUri: 'http://localhost', // Standard redirect URI for desktop apps
        scope: 'email https://www.googleapis.com/auth/userinfo.profile',
      );
      try {
        final result = await DesktopWebviewAuth.signIn(googleSignInArgs);
        if (result == null) return;
        final credential = GoogleAuthProvider.credential(
          accessToken: result.accessToken,
        );
        await _auth.signInWithCredential(credential);
      } catch (e) {
        debugPrint('[Auth] Desktop Google Sign-in error: $e');
      }
      return;
    }

    final googleUser = await _googleSignIn.signIn();
    if (googleUser == null) return; // User cancelled

    final googleAuth = await googleUser.authentication;
    final credential = GoogleAuthProvider.credential(
      accessToken: googleAuth.accessToken,
      idToken: googleAuth.idToken,
    );

    await _auth.signInWithCredential(credential);
  }

  // ── Email/Password Sign-In ──
  Future<void> loginWithEmail(String email, String password) async {
    await _auth.signInWithEmailAndPassword(email: email, password: password);
  }

  // ── Email/Password Sign-Up ──
  Future<void> signupWithEmail(
    String email,
    String password,
    String displayName,
  ) async {
    await _auth.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );
    // Update both Firebase Auth and Firestore to prevent race conditions 
    // where _onAuthChanged writes "Pulse User" before the name is set.
    await updateUserProfile(displayName: displayName);
  }

  // ── Password Reset ──
  Future<void> resetPassword(String email) async {
    await _auth.sendPasswordResetEmail(email: email);
  }

  // ── Update Profile (mirrors updateUserProfile in AuthContext.jsx) ──
  Future<void> updateUserProfile({
    String? displayName,
    String? photoURL,
  }) async {
    final user = _auth.currentUser;
    if (user == null) return;

    if (photoURL != null && photoURL.isEmpty) {
      photoURL = 'assets/avatars/4.jpeg';
    }

    // Update Firebase Auth profile (skip base64 images — too large)
    if (displayName != null) await user.updateDisplayName(displayName);
    if (photoURL != null && !photoURL.startsWith('data:image')) {
      await user.updatePhotoURL(photoURL);
    }

    // Update Firestore (always includes all fields, even base64)
    final updates = <String, dynamic>{
      'lastUpdated': FieldValue.serverTimestamp(),
    };
    if (displayName != null) updates['displayName'] = displayName;
    if (photoURL != null) updates['photoURL'] = photoURL;

    await _db.collection('users').doc(user.uid).set(
          updates,
          SetOptions(merge: true),
        );

    // Live-sync avatar and name changes to support_channels for the Admin dashboard
    final supportChannelUpdates = <String, dynamic>{};
    if (displayName != null) supportChannelUpdates['userName'] = displayName;
    if (photoURL != null) supportChannelUpdates['userPhotoURL'] = photoURL;
    
    if (supportChannelUpdates.isNotEmpty) {
      try {
        await _db.collection('support_channels').doc(user.uid).update(
          supportChannelUpdates,
        );
      } catch (e) {
        // This will throw if the document doesn't exist (i.e. user never started a chat).
        // That's exactly what we want, so we just log it and move on.
        debugPrint('[LiveSync] Skipped or failed to update support_channels: $e');
      }
    }

    // Update local state
    state = state.copyWith(
      displayName: displayName ?? state.displayName,
      photoURL: photoURL ?? state.photoURL,
    );
  }

  // ── Update Last Active Time ──
  DateTime? _lastActiveUpdate;
  Future<void> updateLastActive() async {
    final user = _auth.currentUser;
    if (user == null) return;

    final now = DateTime.now();
    // Throttle updates to once every 30 minutes to save Firestore writes
    if (_lastActiveUpdate != null && now.difference(_lastActiveUpdate!).inMinutes < 30) {
      return;
    }
    
    _lastActiveUpdate = now;

    try {
      await _db.collection('users').doc(user.uid).set(
        {'lastActiveAt': FieldValue.serverTimestamp()},
        SetOptions(merge: true),
      );
    } catch (e) {
      debugPrint('[Auth] Failed to update lastActiveAt: $e');
    }
  }

  // ── Update Playback Stats (Buffered Locally, Flushed in 1 Batch on Next Open / 30-Min Expiry) ──
  static const _statsBufferTtlMs = 30 * 60 * 1000;
  Future<void> _statsOpQueue = Future.value();

  Future<T> _runSerializedStatsOp<T>(Future<T> Function() op) {
    final completer = Completer<T>();
    _statsOpQueue = _statsOpQueue.then((_) async {
      try {
        completer.complete(await op());
      } catch (e, st) {
        completer.completeError(e, st);
      }
    });
    return completer.future;
  }

  Future<void> updatePlaybackStats({
    required String videoId,
    required int secondsListened,
    required String title,
    required String artist,
    String cover = '',
  }) => _runSerializedStatsOp(() async {
    final user = _auth.currentUser;
    if (user == null) return;

    // Cap seconds per event (like backend MAX_SECONDS_PER_EVENT = 120)
    final actualSeconds = secondsListened > 120 ? 120 : secondsListened;
    if (actualSeconds <= 0) return;

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final date = DateTime.now().toIso8601String().split('T')[0];
    final artistKeyRaw = (artist.isEmpty ? 'unknown' : artist)
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), '_')
        .replaceAll(RegExp(r'[^a-z0-9_]'), '');
    final artistKeyBase =
        artistKeyRaw.length > 100 ? artistKeyRaw.substring(0, 100) : artistKeyRaw;
    final artistKey = artistKeyBase.isEmpty ? 'unknown' : artistKeyBase;

    bool shouldFlush = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = 'pending_stats_buffer_${user.uid}';
      final raw = prefs.getString(key);
      final Map<String, dynamic> buffer = raw != null
          ? Map<String, dynamic>.from(jsonDecode(raw) as Map)
          : <String, dynamic>{
              'firstQueuedAtMs': nowMs,
              'lifetimeSeconds': 0,
              'dates': <String, dynamic>{},
              'songs': <String, dynamic>{},
              'artists': <String, dynamic>{},
            };

      buffer['lifetimeSeconds'] = ((buffer['lifetimeSeconds'] ?? 0) as num).toInt() + actualSeconds;

      final dates = Map<String, dynamic>.from((buffer['dates'] ?? <String, dynamic>{}) as Map);
      dates[date] = ((dates[date] ?? 0) as num).toInt() + actualSeconds;
      buffer['dates'] = dates;

      final songs = Map<String, dynamic>.from((buffer['songs'] ?? <String, dynamic>{}) as Map);
      final existingSong = songs[videoId] != null
          ? Map<String, dynamic>.from(songs[videoId] as Map)
          : <String, dynamic>{
              'videoId': videoId,
              'totalSeconds': 0,
              'playCount': 0,
            };
      existingSong['title'] = title;
      existingSong['artist'] = artist;
      existingSong['cover'] = cover;
      existingSong['totalSeconds'] = ((existingSong['totalSeconds'] ?? 0) as num).toInt() + actualSeconds;
      existingSong['playCount'] = ((existingSong['playCount'] ?? 0) as num).toInt() + 1;
      existingSong['lastPlayedMs'] = nowMs;
      songs[videoId] = existingSong;
      buffer['songs'] = songs;

      final artists = Map<String, dynamic>.from((buffer['artists'] ?? <String, dynamic>{}) as Map);
      final existingArtist = artists[artistKey] != null
          ? Map<String, dynamic>.from(artists[artistKey] as Map)
          : <String, dynamic>{
              'artistKey': artistKey,
              'totalSeconds': 0,
              'playCount': 0,
            };
      existingArtist['artist'] = artist;
      existingArtist['cover'] = cover;
      existingArtist['totalSeconds'] =
          ((existingArtist['totalSeconds'] ?? 0) as num).toInt() + actualSeconds;
      existingArtist['playCount'] = ((existingArtist['playCount'] ?? 0) as num).toInt() + 1;
      existingArtist['lastPlayedMs'] = nowMs;
      artists[artistKey] = existingArtist;
      buffer['artists'] = artists;

      await prefs.setString(key, jsonEncode(buffer));

      // Keep Recently Played UI updated immediately with 0 Firestore reads/writes.
      // Await before flushing so it never races with prefs.remove(key) below.
      await ref.read(statsProvider.notifier).recordLocalRecentPlay(
        videoId: videoId,
        title: title,
        artist: artist,
        cover: cover,
      );

      final firstQueuedAtMs = ((buffer['firstQueuedAtMs'] ?? nowMs) as num).toInt();
      shouldFlush = nowMs - firstQueuedAtMs >= _statsBufferTtlMs;
    } catch (e) {
      debugPrint('[Auth] Failed to buffer local stats: $e');
    }

    if (shouldFlush) {
      await _flushPendingStatsInternal(user.uid);
    }
  });

  /// Flushes all locally buffered playback stats to Firestore in a single batch.
  Future<void> flushPendingStats(String uid) =>
      _runSerializedStatsOp(() => _flushPendingStatsInternal(uid));

  Future<void> _flushPendingStatsInternal(String uid) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = 'pending_stats_buffer_$uid';
      final raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) return;

      final buffer = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      final lifetimeSeconds = ((buffer['lifetimeSeconds'] ?? 0) as num).toInt();
      final dates = Map<String, dynamic>.from((buffer['dates'] ?? <String, dynamic>{}) as Map);
      final songs = Map<String, dynamic>.from((buffer['songs'] ?? <String, dynamic>{}) as Map);
      final artists = Map<String, dynamic>.from((buffer['artists'] ?? <String, dynamic>{}) as Map);

      if (lifetimeSeconds <= 0 && dates.isEmpty && songs.isEmpty && artists.isEmpty) {
        await prefs.remove(key);
        return;
      }

      final List<({void Function(WriteBatch) write, VoidCallback onCommit})> ops = [];

      // 1. Daily listening buckets
      dates.forEach((date, secVal) {
        final sec = (secVal as num).toInt();
        if (sec <= 0) return;
        final statsRef = _db.collection('users').doc(uid).collection('listeningStats').doc(date);
        ops.add((
          write: (b) => b.set(statsRef, {
                'date': date,
                'totalSeconds': FieldValue.increment(sec),
                'updatedAt': FieldValue.serverTimestamp(),
              }, SetOptions(merge: true)),
          onCommit: () => dates.remove(date),
        ));
      });

      // 1b. Root user document (lifetime totals)
      if (lifetimeSeconds > 0) {
        final userRef = _db.collection('users').doc(uid);
        ops.add((
          write: (b) => b.set(userRef, {
                'lifetimeTotalSeconds': FieldValue.increment(lifetimeSeconds),
                'lastUpdated': FieldValue.serverTimestamp(),
              }, SetOptions(merge: true)),
          onCommit: () => buffer['lifetimeSeconds'] = 0,
        ));
      }

      // 2. Per-song stats & history (batched together, 1 write per unique song per flush)
      songs.forEach((videoId, val) {
        final s = Map<String, dynamic>.from(val as Map);
        final sec = ((s['totalSeconds'] ?? 0) as num).toInt();
        final plays = ((s['playCount'] ?? 0) as num).toInt();
        final lastMs = ((s['lastPlayedMs'] ?? DateTime.now().millisecondsSinceEpoch) as num).toInt();
        final lastTs = Timestamp.fromMillisecondsSinceEpoch(lastMs);
        final songRef = _db.collection('users').doc(uid).collection('songStats').doc(videoId);
        final historyRef = _db.collection('users').doc(uid).collection('history').doc(videoId);
        ops.add((
          write: (b) {
            b.set(songRef, {
              'videoId': videoId,
              'title': s['title'] ?? '',
              'artist': s['artist'] ?? '',
              'cover': s['cover'] ?? '',
              'totalSeconds': FieldValue.increment(sec),
              'playCount': FieldValue.increment(plays),
              'lastPlayedAt': lastTs,
            }, SetOptions(merge: true));
            b.set(historyRef, {
              'videoId': videoId,
              'playedAt': lastTs,
            }, SetOptions(merge: true));
          },
          onCommit: () => songs.remove(videoId),
        ));
      });

      // 3. Per-artist stats
      artists.forEach((artistKey, val) {
        final a = Map<String, dynamic>.from(val as Map);
        final sec = ((a['totalSeconds'] ?? 0) as num).toInt();
        final plays = ((a['playCount'] ?? 0) as num).toInt();
        final lastMs = ((a['lastPlayedMs'] ?? DateTime.now().millisecondsSinceEpoch) as num).toInt();
        final artistRef = _db.collection('users').doc(uid).collection('artistStats').doc(artistKey);
        ops.add((
          write: (b) => b.set(artistRef, {
                'artistKey': artistKey,
                'artist': a['artist'] ?? '',
                'cover': a['cover'] ?? '',
                'totalSeconds': FieldValue.increment(sec),
                'playCount': FieldValue.increment(plays),
                'lastPlayedAt': Timestamp.fromMillisecondsSinceEpoch(lastMs),
              }, SetOptions(merge: true)),
          onCommit: () => artists.remove(artistKey),
        ));
      });

      // Commit in chunks of <= 220 entries (max 440 Firestore writes, safely below 500-op limit)
      // and checkpoint after each chunk so a partial failure never double-increments.
      for (var i = 0; i < ops.length; i += 220) {
        final chunk = ops.sublist(i, i + 220 > ops.length ? ops.length : i + 220);
        final batch = _db.batch();
        for (final op in chunk) {
          op.write(batch);
        }
        await batch.commit();
        for (final op in chunk) {
          op.onCommit();
        }
        if (i + 220 < ops.length) {
          buffer['dates'] = dates;
          buffer['songs'] = songs;
          buffer['artists'] = artists;
          await prefs.setString(key, jsonEncode(buffer));
        }
      }
      await prefs.remove(key);
      // Invalidate cached timeframe snapshots so other tabs don't serve pre-flush data
      // without the cleared buffer.
      for (final tf in const ['day', 'week', 'month', 'year']) {
        await prefs.remove('stats_cache_${uid}_$tf');
        await prefs.remove('stats_cache_ts_${uid}_$tf');
      }
      ref.read(statsProvider.notifier).onBufferFlushed();
      if (lifetimeSeconds > 0 && _cachedUserDocUid == uid && _cachedUserDocData != null) {
        final curLife = ((_cachedUserDocData!['lifetimeTotalSeconds'] ?? 0) as num).toInt();
        _cachedUserDocData = {
          ..._cachedUserDocData!,
          'lifetimeTotalSeconds': curLife + lifetimeSeconds,
        };
      }
      if (kDebugMode) {
        debugPrint('[Auth] Flushed buffered stats: ${songs.length} songs, ${artists.length} artists, ${lifetimeSeconds}s');
      }
    } catch (e) {
      debugPrint('[Auth] Buffered stats flush failed (will retry on next open): $e');
    }
  }

  // ── Logout ──
  Future<void> logout() async {
    final uid = _auth.currentUser?.uid;
    if (uid != null) {
      await flushPendingStats(uid);
    }
    _cachedUserDocData = null;
    _cachedUserDocUid = null;
    if (kIsWeb || (!Platform.isWindows && !Platform.isLinux)) {
      await _googleSignIn.signOut();
    }
    await _auth.signOut();
  }
}

// ── Provider Registration ───────────────────────────────────────────────────

final authProvider = NotifierProvider<AuthNotifier, AuthState>(
  AuthNotifier.new,
);

