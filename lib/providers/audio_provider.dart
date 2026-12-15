import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart' show debugPrint, listEquals;
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:audio_service/audio_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/utils/toast_utils.dart';
import 'package:media_kit/media_kit.dart';

import '../services/wakelock_manager.dart';
import '../data/api/music_api.dart';
import '../data/models/song.dart';
import '../core/utils/thumbnail_utils.dart';
import '../services/audio_handler.dart';
import '../services/crossfade_engine.dart';
import '../services/stream_extractor.dart';
import '../main.dart' show scaffoldMessengerKey;
import 'auth_provider.dart';
import 'download_provider.dart';
import 'settings_provider.dart';
import 'playlist_provider.dart';
import 'package:pulse/l10n/generated/app_localizations.dart';
import 'sleep_timer_provider.dart';

// ── Audio State ─────────────────────────────────────────────────────────────

enum RepeatMode { off, all, one }

class AudioState {
  final Song? currentSong;
  final String? contextPlaylistId;
  final bool isPlaying;
  final bool isLoading;
  final Duration progress;
  final Duration duration;
  final List<Song> queue;
  final List<Song> baseQueue; // Original unshuffled queue
  final List<Song> history;
  final bool isShuffled;
  final RepeatMode repeatMode;

  const AudioState({
    this.currentSong,
    this.contextPlaylistId,
    this.isPlaying = false,
    this.isLoading = false,
    this.progress = Duration.zero,
    this.duration = Duration.zero,
    this.queue = const [],
    this.baseQueue = const [],
    this.history = const [],
    this.isShuffled = false,
    this.repeatMode = RepeatMode.off,
  });

  AudioState copyWith({
    Song? currentSong,
    String? contextPlaylistId,
    bool clearContextPlaylistId = false,
    bool? isPlaying,
    bool? isLoading,
    Duration? progress,
    Duration? duration,
    List<Song>? queue,
    List<Song>? baseQueue,
    List<Song>? history,
    bool? isShuffled,
    RepeatMode? repeatMode,
  }) {
    return AudioState(
      currentSong: currentSong ?? this.currentSong,
      contextPlaylistId: clearContextPlaylistId ? null : (contextPlaylistId ?? this.contextPlaylistId),
      isPlaying: isPlaying ?? this.isPlaying,
      isLoading: isLoading ?? this.isLoading,
      progress: progress ?? this.progress,
      duration: duration ?? this.duration,
      queue: queue ?? this.queue,
      baseQueue: baseQueue ?? this.baseQueue,
      history: history ?? this.history,
      isShuffled: isShuffled ?? this.isShuffled,
      repeatMode: repeatMode ?? this.repeatMode,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AudioState &&
        other.currentSong == currentSong &&
        other.contextPlaylistId == contextPlaylistId &&
        other.isPlaying == isPlaying &&
        other.isLoading == isLoading &&
        other.progress == progress &&
        other.duration == duration &&
        listEquals(other.queue, queue) &&
        listEquals(other.baseQueue, baseQueue) &&
        listEquals(other.history, history) &&
        other.isShuffled == isShuffled &&
        other.repeatMode == repeatMode;
  }

  @override
  int get hashCode {
    return Object.hash(
      currentSong,
      contextPlaylistId,
      isPlaying,
      isLoading,
      progress,
      duration,
      Object.hashAll(queue),
      Object.hashAll(baseQueue),
      Object.hashAll(history),
      isShuffled,
      repeatMode,
    );
  }
}

// ── Audio Provider ──────────────────────────────────────────────────────────

/// Port of AudioContext.jsx (983 lines) → Riverpod Notifier.
///
/// Manages: playback, queue, shuffle, repeat, crossfade, background playback,
/// lock screen controls, wake lock, and playback stats.
class AudioNotifier extends Notifier<AudioState> {
  late PulseAudioHandler _handler;
  late CrossfadeEngine _crossfadeEngine;
  final _musicApi = MusicApi();

  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<Duration>? _durationSub;
  StreamSubscription<bool>? _playingSub;
  StreamSubscription<bool>? _bufferingSub;

  /// Incremented on each new song load to cancel stale async operations.
  /// Mirrors `loadGenRef` in AudioContext.jsx (line 43).
  int _loadGeneration = 0;

  /// Whether the stats threshold has been reached for the current song.
  /// Mirrors `statsThresholdReached` ref in AudioContext.jsx (line 39).
  bool _statsThresholdReached = false;

  String? _preloadedNextSongId;
  bool _isPreloadingNext = false;
  bool _hasEagerPreloaded = false;
  int _userQueueCount = 0;

  static const String _playbackCacheKey = 'pulse_playback_state';
  bool _needsRestoreOpen = false;
  bool _isSeekingInitialPosition = false;
  DateTime _lastSaveTime = DateTime.fromMillisecondsSinceEpoch(0);
  AppLifecycleListener? _lifecycleListener;

  int _consecutiveFailures = 0;

  bool _isInitialized = false;

  @override
  AudioState build() {
    ref.onDispose(_dispose);
    
    // Sync the notification/lock screen like button when playlists change from the app UI
    ref.listen(playlistProvider, (previous, next) {
      if (!_isInitialized) return;
      final current = state.currentSong;
      if (current != null) {
        final isLiked = ref.read(playlistProvider.notifier).isLiked(current.videoId);
        _handler.updateLikedState(isLiked);
      }
    });

    // When the user toggles Data Saver or changes streaming quality, invalidate
    // any preloaded next-song URL so the correct quality is used on the next skip.
    ref.listen(settingsProvider, (previous, next) {
      if (!_isInitialized) return;
      final prevQuality = previous?.dataSaverMode == true ? 'low' : previous?.streamingQuality;
      final nextQuality = next.dataSaverMode ? 'low' : next.streamingQuality;
      if (prevQuality != nextQuality && _preloadedNextSongId != null) {
        StreamExtractor.invalidateCache(_preloadedNextSongId!);
        _preloadedNextSongId = null;
        _hasEagerPreloaded = false;
        _crossfadeEngine.cancelCrossfade(); // drop the buffered wrong-quality audio
      }
    });

    // Sync EQ settings to the audio handler
    ref.listen(settingsProvider, (previous, next) {
      if (!_isInitialized) return;
      if (previous?.equalizerEnabled != next.equalizerEnabled || previous?.equalizerGains != next.equalizerGains) {
         _handler.setEqualizerState(enabled: next.equalizerEnabled, gains: next.equalizerGains);
      }
    });

    // Initialization is deferred — must call initialize() after handler is ready.
    return const AudioState();
  }

  /// Initialize with the audio handler (must be called after AudioService.init).
  void initialize(PulseAudioHandler handler) {
    _handler = handler;
    _isInitialized = true;
    _handler.isSleepTimerExpired = () => ref.read(sleepTimerProvider).isExpired;
    
    _crossfadeEngine = CrossfadeEngine(
      primaryPlayer: _handler.primaryPlayer,
      crossfadePlayer: _handler.crossfadePlayer,
    );

    // Apply initial EQ state
    final settings = ref.read(settingsProvider);
    _handler.setEqualizerState(enabled: settings.equalizerEnabled, gains: settings.equalizerGains);

    // Wire up handler callbacks for lock screen controls
    _handler.onTrackEnded = _onTrackEnded;
    _handler.onSkipToNext = playNext;
    _handler.onSkipToPrevious = playPrev;
    _handler.onPlayRequested = () {
      if (_needsRestoreOpen) {
        togglePlay();
        return true;
      }
      return false;
    };
    _handler.onLikePressed = () {
      final song = state.currentSong;
      if (song != null) {
        final wasLiked = ref.read(playlistProvider.notifier).isLiked(song.videoId);
        ref.read(playlistProvider.notifier).toggleLike(song);
        _handler.updateLikedState(!wasLiked);
      }
    };

    // Wire up crossfade callbacks
    _crossfadeEngine.onSwapComplete = _onCrossfadeSwapComplete;
    _crossfadeEngine.onMidpointReached = _onCrossfadeMidpoint;

    // Listen to the primary player's streams
    _attachPlayerListeners(_handler.primaryPlayer);

    // Save playback state when app goes to background or detaches
    _lifecycleListener = AppLifecycleListener(
      onPause: () => _savePlaybackState(force: true),
      onHide: () => _savePlaybackState(force: true),
      onDetach: () => _savePlaybackState(force: true),
    );

    // Restore last played song, timestamp, and queue immediately
    _restorePlaybackState();
  }
  void _attachPlayerListeners(Player player) {
    _positionSub?.cancel();
    _durationSub?.cancel();
    _playingSub?.cancel();
    _bufferingSub?.cancel();

    // Sync immediate states from the player (in case streams already emitted)
    state = state.copyWith(
      progress: player.state.position,
      duration: player.state.duration,
      isPlaying: player.state.playing,
      isLoading: player.state.buffering,
    );
    if (player.state.duration != Duration.zero) {
      _updateMediaItemDuration(player.state.duration);
    }

      // Position updates
      _positionSub = player.stream.position.listen((position) {
        if (!_needsRestoreOpen && !_isSeekingInitialPosition) {
          state = state.copyWith(
            progress: position,
            isLoading: (state.isLoading && state.isPlaying && !player.state.buffering)
                ? false
                : state.isLoading,
          );
          if (state.isPlaying) {
            _savePlaybackState();
          }
        }

        final dur = player.state.duration;
        final posSeconds = position.inSeconds;

        // Eagerly preload the next song after 1 second of playback to ensure instant skips
        if (!_hasEagerPreloaded && posSeconds >= 1) {
          _hasEagerPreloaded = true;
          _preloadNextSong();
        }

        // ── Crossfade trigger (mirrors timeupdate handler, lines 194-213) ──
        final settings = ref.read(settingsProvider);
        final fadeSeconds = settings.crossfadeDuration;

        if (fadeSeconds > 0 && dur.inSeconds > 0) {
          final timeLeftMs = dur.inMilliseconds - position.inMilliseconds;
          final timeLeftSeconds = timeLeftMs / 1000.0;

          // 1. Preload next song's URL 15 seconds before the crossfade starts (fallback if eager preload missed)
          if (!_hasEagerPreloaded && timeLeftSeconds <= (fadeSeconds + 15) && timeLeftSeconds > fadeSeconds) {
            _hasEagerPreloaded = true;
            _preloadNextSong();
          }

          // 2. Trigger crossfade
          if (!_crossfadeEngine.isCrossfading &&
              !_isCrossfadePending &&
              timeLeftSeconds <= fadeSeconds &&
              timeLeftSeconds > 0) {
            _triggerCrossfade(fadeSeconds);
          }
        }

      // ── Stats tracking (mirrors lines 216-223) ──
      if (!_statsThresholdReached && dur.inSeconds > 0) {
        if (posSeconds > 30 || posSeconds > dur.inSeconds / 2) {
          _reportStats();
          _statsThresholdReached = true;
        }
      }
    });

    // Duration updates
    _durationSub = player.stream.duration.listen((duration) {
      if (duration == Duration.zero && state.isLoading && state.duration > Duration.zero) {
        return;
      }
      state = state.copyWith(duration: duration);
      _updateMediaItemDuration(duration);
    });

    // Player state updates
    _playingSub = player.stream.playing.listen((playing) {
      state = state.copyWith(
        isPlaying: playing,
        isLoading: (playing && !player.state.buffering) ? false : state.isLoading,
      );

      // Wake lock management
      WakelockManager().setPlaying(playing);
    });

    _bufferingSub = player.stream.buffering.listen((buffering) {
      // Ignore spurious buffering:false emitted by player.stop() during URL extraction.
      if (!buffering && state.isLoading && !player.state.playing && player.state.position.inSeconds == 0) {
        return;
      }
      state = state.copyWith(
        isLoading: buffering,
      );
    });
  }

  /// Called when a track finishes playing (not via crossfade).
  /// Mirrors the `onEnded` handler in AudioContext.jsx (lines 240-253).
  void _onTrackEnded() {
    // If crossfade already handled or is pending transition, skip.
    if (_crossfadeEngine.isCrossfading || _isCrossfadePending) return;

    if (state.repeatMode == RepeatMode.one) {
      // If native LoopMode.one fails (common with offline files on some Android devices), 
      // this fallback will manually restart the song.
      _crossfadeEngine.primaryPlayer.seek(Duration.zero);
      if (!ref.read(sleepTimerProvider).isExpired) {
        _crossfadeEngine.primaryPlayer.play();
      }
    } else {
      playNext();
    }
  }

  // ── Core play function ─────────────────────────────────────────────────────
  // Port of `playSong()` from AudioContext.jsx (lines 636-770).

  Future<void> _openAndStartPlayer(
    Player player,
    Media media, {
    required bool shouldPlay,
    Duration? initialPosition,
  }) async {
    final hasInitialSeek =
        initialPosition != null && initialPosition > Duration.zero;
    if (!hasInitialSeek) {
      await player.open(media, play: shouldPlay);
      return;
    }

    _isSeekingInitialPosition = true;
    try {
      await player.open(media, play: false);
      if (player.state.duration == Duration.zero) {
        try {
          await player.stream.duration
              .firstWhere((d) => d > Duration.zero)
              .timeout(const Duration(seconds: 3));
        } catch (_) {}
      }
      await player.seek(initialPosition);
    } finally {
      _isSeekingInitialPosition = false;
    }
    if (shouldPlay) {
      await player.play();
    }
  }

  Future<void> playSong(
    Song song, {
    String? offlineFilePath,
    bool clearQueue = false,
    String? contextPlaylistId,
    bool isPrev = false,
    bool isManual = false,
    Duration? initialPosition,
    bool isResume = false,
  }) async {
    _needsRestoreOpen = false;
    if (isManual && ref.read(sleepTimerProvider).isExpired) {
      ref.read(sleepTimerProvider.notifier).cancelTimer();
    }

    // Normalize (mirrors lines 638-643)
    final normalizedSong = song.copyWith(
      id: song.videoId.isNotEmpty ? song.videoId : song.id,
      videoId: song.videoId.isNotEmpty ? song.videoId : song.id,
    );

    // Guard: only valid 11-char YouTube video IDs unless offline
    if (normalizedSong.videoId.isEmpty ||
        (normalizedSong.videoId.length != 11 &&
            offlineFilePath == null)) {
      return;
    }

    // Same song → toggle play/pause (mirrors lines 654-658)
    if (!isResume &&
        state.currentSong != null &&
        state.currentSong!.videoId == normalizedSong.videoId &&
        offlineFilePath == null) {
      if (contextPlaylistId != null && contextPlaylistId != state.contextPlaylistId) {
        state = state.copyWith(contextPlaylistId: contextPlaylistId);
      }
      togglePlay();
      return;
    }

    // Push current to history (mirrors lines 660-663)
    if (state.currentSong != null && !isPrev && !isResume) {
      final newHistory = [state.currentSong!, ...state.history];
      state = state.copyWith(
        history: newHistory.length > 50
            ? newHistory.sublist(0, 50)
            : newHistory,
      );
    }

    // ── Fast path: next song already buffered in the crossfade player ──
    // Skip cancelCrossfade (which would destroy the buffer) and setUrl entirely.
    // Only possible for online songs — offline/downloads always use the normal path.
    final canInstantSwap = offlineFilePath == null &&
        _preloadedNextSongId == normalizedSong.videoId &&
        _crossfadeEngine.isPrepared;

    // Cancel any active crossfade, but ONLY if we can't fast-swap
    // (cancelling destroys the pre-buffered audio).
    if (!canInstantSwap) {
      _crossfadeEngine.cancelCrossfade();
    }
    _isCrossfadePending = false;
    _pendingCrossfadeSong = null;
    _pendingLoopQueue = null;

    // Reset state for new song
    _statsThresholdReached = false;
    _hasEagerPreloaded = false;
    _isSeekingInitialPosition =
        initialPosition != null && initialPosition > Duration.zero;
    final myGen = ++_loadGeneration;
    bool isStale() => _loadGeneration != myGen;

    // Force audio_service to buffering state so it holds the background wake lock.
    // Skip this on the fast path — no network round-trip is happening.
    if (!canInstantSwap) {
      _handler.setBufferingState();
    }

    final shouldClearContext = normalizedSong.playlistId == '__suggested__' ||
        (clearQueue && contextPlaylistId == null);

    if (clearQueue) _userQueueCount = 0;
    state = state.copyWith(
      isLoading: !canInstantSwap, // no loading spinner on instant swap
      currentSong: normalizedSong,
      contextPlaylistId: isResume ? state.contextPlaylistId : contextPlaylistId,
      clearContextPlaylistId: !isResume && shouldClearContext,
      isPlaying: true,
      progress: initialPosition ?? Duration.zero,
      duration: (isResume && state.duration > Duration.zero)
          ? state.duration
          : Duration.zero,
      queue: clearQueue ? [] : state.queue,
      baseQueue: clearQueue ? [] : state.baseQueue,
    );
    _savePlaybackState(force: true);

    // ── Proactive queue fetch (non-blocking) ──
    // Refetch when queue has <= 9 songs remaining so it fetches suggestions.
    // Done early so it fetches in parallel with the slow stream extraction below.
    if (state.queue.length <= 9) {
      _fetchWatchNext(normalizedSong.videoId);
    }

    // Track recently played playlist order for Home -> Recent Playlists
    final activePlaylistId = isResume ? state.contextPlaylistId : contextPlaylistId;
    if (activePlaylistId != null &&
        activePlaylistId.isNotEmpty &&
        activePlaylistId != '__suggested__') {
      ref.read(recentPlaylistIdsProvider.notifier).recordPlay(activePlaylistId);
    }

    // Update media notification (mirrors lines 360-365)
    _updateMediaItem(normalizedSong);

    // Sync liked state on the notification heart icon
    final isLiked = ref.read(playlistProvider.notifier).isLiked(normalizedSong.videoId);
    _handler.updateLikedState(isLiked);

    // ── INSTANT SWAP: use pre-buffered player, skip network entirely ──
    if (canInstantSwap) {
      _preloadedNextSongId = null;
      final newPrimary = await _crossfadeEngine.instantSwap();
      if (isStale()) return;
      if (newPrimary != null) {
        // Wire listeners and OS handler to the new primary
        _attachPlayerListeners(newPrimary);
        _handler.setPrimaryPlayer(newPrimary);
        // Player is already loaded — just play
        newPrimary.setVolume(100.0);
        if (!ref.read(sleepTimerProvider).isExpired) {
          await _handler.requestAudioFocus();
          if (isStale()) return;
          await newPrimary.play();
        }
        if (isStale()) return;
        // Sync real duration now that player is active
        state = state.copyWith(
          isLoading: false,
          duration: newPrimary.state.duration,
          progress: newPrimary.state.position,
        );
        _consecutiveFailures = 0;
        return;
      }
      // instantSwap returned null — fall through to normal path
      _handler.setBufferingState();
      state = state.copyWith(isLoading: true);
    }

    try {
      final player = _crossfadeEngine.primaryPlayer;

      // Stop current playback
      await player.stop();

      // Apply the current EQ state NOW — this is the most reliable moment:
      // the old audio pipeline is torn down, the new one hasn't started yet.
      // Await ensures af is set in MPV's state before player.open() builds the new pipeline.
      await _handler.applyCurrentFilter(player);

      // ── OFFLINE PATH (mirrors lines 708-713) ──
      if (offlineFilePath != null) {
        await player.setVolume(100.0);
        final shouldPlay = !ref.read(sleepTimerProvider).isExpired;
        if (shouldPlay) {
          await _handler.requestAudioFocus();
          if (isStale()) return;
        }
        await _openAndStartPlayer(
          player,
          Media(offlineFilePath),
          shouldPlay: shouldPlay,
          initialPosition: initialPosition,
        );
        if (isStale()) return;
        state = state.copyWith(isLoading: false);
        return;
      }

      // ── Check downloads DB (mirrors lines 717-731) ──
      final downloads = ref.read(downloadProvider.notifier);
      if (normalizedSong.videoId.length == 11) {
        final downloaded = await downloads.isDownloaded(normalizedSong.videoId);
        if (isStale()) return;
        if (downloaded) {
          final localPath =
              await downloads.getFilePath(normalizedSong.videoId);
          if (isStale()) return;
          if (localPath != null) {
            await player.setVolume(100.0);
            final shouldPlay = !ref.read(sleepTimerProvider).isExpired;
            if (shouldPlay) {
              await _handler.requestAudioFocus();
              if (isStale()) return;
            }
            await _openAndStartPlayer(
              player,
              Media(localPath),
              shouldPlay: shouldPlay,
              initialPosition: initialPosition,
            );
            if (isStale()) return;
            state = state.copyWith(isLoading: false);
            return;
          }
        }
      }
      if (isStale()) return;

      // ── Debounce rapid skipping ──
      await Future.delayed(const Duration(milliseconds: 200));
      if (isStale()) return;

      // ── Stream via youtube_explode_dart v2.5.3 (client-side, on-device) ──
      // Extraction runs on the user's phone with their own IP.
      // URL is IP-locked to the phone → phone plays it → always works.
      // If extraction fails, throw immediately with a clear message.
      final settings = ref.read(settingsProvider);
      final streamQuality = settings.dataSaverMode ? 'low' : settings.streamingQuality;
      
      int retryCount = 0;
      const maxRetries = 1;
      bool success = false;
      
      while (retryCount <= maxRetries && !success) {
        try {
          final streamUrl = await StreamExtractor.getAudioStreamUrl(
            normalizedSong.videoId, quality: streamQuality,
          ).timeout(
            const Duration(seconds: 10),
            onTimeout: () => throw TimeoutException('Stream extraction timed out. Check internet connection.'),
          );
          
          if (isStale()) return;

          await player.setVolume(100.0);
          final shouldPlay = !ref.read(sleepTimerProvider).isExpired;
          if (shouldPlay) {
            await _handler.requestAudioFocus();
            if (isStale()) return;
          }
          await _openAndStartPlayer(
            player,
            Media(
              streamUrl,
              httpHeaders: const {},
            ),
            shouldPlay: shouldPlay,
            initialPosition: initialPosition,
          );
          
          if (isStale()) return;
          success = true; // Loop will exit
          state = state.copyWith(isLoading: player.state.buffering);
        } catch (e) {
          final isNetworkError = e is TimeoutException || e.toString().contains('SocketException') || e.toString().contains('HandshakeException');
          
          if (isNetworkError && retryCount < maxRetries) {
            retryCount++;
            const delaySeconds = 3; // flat 3s delay before retry
            debugPrint('[AudioProvider] Network error fetching stream. Retrying $retryCount/$maxRetries in ${delaySeconds}s...');
            await Future.delayed(Duration(seconds: delaySeconds));
            if (isStale()) return;
          } else {
            rethrow; // If not a network error or out of retries, throw it to the outer catch
          }
        }
      }
      
      _consecutiveFailures = 0; // Reset on success

      // (Queue fetching was moved to the top of the method for parallel execution)
    } catch (e) {
      if (!isStale()) _isSeekingInitialPosition = false;
      debugPrint('[AudioProvider] playSong error: $e');
      StreamExtractor.invalidateCache(normalizedSong.videoId);
      if (!isStale()) {
        state = state.copyWith(isLoading: false);

        _consecutiveFailures++;
        if (_consecutiveFailures <= 2) {
          debugPrint('[AudioProvider] Auto-skipping to next song due to failure...');
          playNext();
        } else {
          // Hard stop after 2 consecutive failures — show toast and release resources.
          _handler.stopCurrent(); // Clears buffering state and drops wake lock
          final ctx = scaffoldMessengerKey.currentContext;
          if (ctx != null && ctx.mounted) {
            ToastUtils.show(ctx, AppLocalizations.of(ctx)!.audioPlaybackFailed);
          }
        }
      }
    }
  }

  // ── Queue controls ─────────────────────────────────────────────────────────
  // Port of playNext/playPrev from AudioContext.jsx (lines 774-863).

  void playNext() {
    _statsThresholdReached = false;

    if (state.queue.isNotEmpty) {
      if (_userQueueCount > 0) _userQueueCount--;
      final nextSong = state.queue.first;
      final rest = state.queue.sublist(1);
      state = state.copyWith(queue: rest);
      playSong(nextSong);
      return;
    }

    // If repeat ALL and queue empty, restart from baseQueue (mirrors lines 785-801)
    if (state.repeatMode == RepeatMode.all && state.baseQueue.isNotEmpty) {
      // Only loop over playlist songs, not suggestions
      final playlistBase = state.baseQueue.where((s) => s.playlistId != '__suggested__').toList();
      if (playlistBase.isEmpty) return;

      var rebuilt = state.isShuffled
          ? ([...playlistBase]..shuffle())
          : [...playlistBase];
      final first = rebuilt.first;
      final rest = rebuilt.sublist(1);
      state = state.copyWith(queue: rest);
      playSong(first);
      return;
    }

    // Queue empty — fetch watch-next (mirrors lines 803-834)
    final currentId = state.currentSong?.videoId;
    if (currentId != null && currentId.isNotEmpty) {
      _fetchWatchNextAndPlayFirst(currentId);
    } else {
      state = state.copyWith(isPlaying: false, progress: Duration.zero);
      _crossfadeEngine.primaryPlayer.stop();
    }
  }

  void playPrev() {
    // If >3s into song, restart it (mirrors lines 839-843)
    final posSeconds = state.progress.inSeconds;
    if (posSeconds > 3) {
      _crossfadeEngine.primaryPlayer.seek(Duration.zero);
      state = state.copyWith(progress: Duration.zero);
      return;
    }

    // Go to previous from history (mirrors lines 844-858)
    if (state.history.isNotEmpty) {
      final prevSong = state.history.first;
      final restHistory = state.history.sublist(1);

      // Push current song back to front of queue
      if (state.currentSong != null) {
        state = state.copyWith(
          queue: [state.currentSong!, ...state.queue],
          history: restHistory,
        );
      } else {
        state = state.copyWith(history: restHistory);
      }

      playSong(prevSong, isPrev: true);
    } else {
      // No history: just restart
      _crossfadeEngine.primaryPlayer.seek(Duration.zero);
      state = state.copyWith(progress: Duration.zero);
    }
  }

  /// Add a song after any previously user-queued songs (Spotify-style FIFO),
  /// before the remaining auto-generated/playlist queue.
  void addToQueue(Song song) {
    final normalized = song.copyWith(
      id: song.videoId.isNotEmpty ? song.videoId : song.id,
      videoId: song.videoId.isNotEmpty ? song.videoId : song.id,
    );

    final insertIndex = _userQueueCount.clamp(0, state.queue.length);
    final baseInsertIndex = _userQueueCount.clamp(0, state.baseQueue.length);

    // Only cancel preloaded/active crossfade if we're replacing index 0.
    if (insertIndex == 0) {
      final prevFirst = state.queue.isNotEmpty ? state.queue.first.videoId : null;
      if (prevFirst != normalized.videoId) {
        _crossfadeEngine.cancelCrossfade();
        _preloadedNextSongId = null;
        _hasEagerPreloaded = false;
        _pendingCrossfadeSong = null;
        _pendingLoopQueue = null;
        _isCrossfadePending = false;
      }
    }

    final updatedQueue = List<Song>.from(state.queue)..insert(insertIndex, normalized);
    final updatedBaseQueue = List<Song>.from(state.baseQueue)..insert(baseInsertIndex, normalized);
    _userQueueCount = insertIndex + 1;

    state = state.copyWith(
      queue: updatedQueue,
      baseQueue: updatedBaseQueue,
    );
    _savePlaybackState(force: true);
  }

  /// Play a song from a specific index in the queue.
  /// Removes only that song from the queue and plays it.
  void playFromQueue(int index) {
    if (index < 0 || index >= state.queue.length) return;

    final selectedSong = state.queue[index];
    final updatedQueue = List<Song>.from(state.queue);
    updatedQueue.removeAt(index);
    if (index < _userQueueCount && _userQueueCount > 0) _userQueueCount--;

    state = state.copyWith(
      queue: updatedQueue,
    );

    playSong(selectedSong, isManual: true);
  }

  /// Replace the entire queue.
  /// Mirrors replaceQueue in AudioContext.jsx (lines 878-885).
  void replaceQueue(List<Song> newQueue) {
    _userQueueCount = 0;
    // Replacing the queue completely invalidates any pending or active crossfade.
    _crossfadeEngine.cancelCrossfade();
    _preloadedNextSongId = null;
    _hasEagerPreloaded = false;
    _pendingCrossfadeSong = null;
    _pendingLoopQueue = null;
    _isCrossfadePending = false;

    state = state.copyWith(baseQueue: newQueue);
    if (state.isShuffled) {
      final shuffled = [...newQueue]..shuffle();
      state = state.copyWith(queue: shuffled);
    } else {
      state = state.copyWith(queue: newQueue);
    }
    _savePlaybackState(force: true);
  }

  /// Reorder the queue by dragging
  void reorderQueue(int oldIndex, int newIndex) {
    if (oldIndex < newIndex) {
      newIndex -= 1; // Adjust for the removed item shifting indices down
    }
    if (oldIndex < 0 || oldIndex >= state.queue.length) return;
    if (newIndex < 0 || newIndex > state.queue.length) return;

    final prevFirst = state.queue.isNotEmpty ? state.queue.first.videoId : null;

    final updatedQueue = List<Song>.from(state.queue);
    final item = updatedQueue.removeAt(oldIndex);
    updatedQueue.insert(newIndex, item);

    state = state.copyWith(queue: updatedQueue);
    _savePlaybackState(force: true);

    // If the first item changed, any preloaded/in-progress crossfade is for the wrong song
    final newFirst = updatedQueue.isNotEmpty ? updatedQueue.first.videoId : null;
    if (prevFirst != newFirst) {
      _crossfadeEngine.cancelCrossfade();
      _preloadedNextSongId = null;
      _hasEagerPreloaded = false;
      // Invalidate pending crossfade so midpoint/swap callbacks are no-ops
      _pendingCrossfadeSong = null;
      _pendingLoopQueue = null;
      _isCrossfadePending = false;
    }
  }

  /// Remove a song from the queue
  void removeFromQueue(int index) {
    if (index < 0 || index >= state.queue.length) return;

    // If removing the first item, any preload or active crossfade is now for the wrong song.
    // Cancel everything so Song B doesn't sneak through after being removed.
    if (index == 0) {
      final removedId = state.queue[index].videoId;
      // Cancel if preloaded OR actively crossfading into this song
      if (_preloadedNextSongId == removedId ||
          _pendingCrossfadeSong?.videoId == removedId ||
          _crossfadeEngine.isCrossfading) {
        _crossfadeEngine.cancelCrossfade();
        _preloadedNextSongId = null;
        _hasEagerPreloaded = false;
        // Null out pending crossfade so midpoint/swap callbacks become no-ops
        _pendingCrossfadeSong = null;
        _pendingLoopQueue = null;
        _isCrossfadePending = false;
      }
    }

    final updatedQueue = List<Song>.from(state.queue);
    updatedQueue.removeAt(index);
    if (index < _userQueueCount && _userQueueCount > 0) _userQueueCount--;
    state = state.copyWith(queue: updatedQueue);
    _savePlaybackState(force: true);
    _savePlaybackState(force: true);
  }

  // ── Shuffle / Repeat toggles ───────────────────────────────────────────────
  // Port of toggleShuffle (line 887) and toggleRepeat (line 903).

  void toggleShuffle() {
    final prevFirst = state.queue.isNotEmpty ? state.queue.first.videoId : null;
    final newShuffled = !state.isShuffled;
    List<Song> newQueue;

    if (newShuffled) {
      // Separate playlist songs from YouTube suggestions
      final playlistSongs = state.queue.where((s) => s.playlistId != '__suggested__').toList();
      final suggestions = state.queue.where((s) => s.playlistId == '__suggested__').toList();

      // Shuffle only the playlist songs, keep suggestions at the end (untouched)
      playlistSongs.shuffle();
      newQueue = [...playlistSongs, ...suggestions];
    } else {
      // Restore un-shuffled order but filter out consumed songs
      newQueue = state.baseQueue
          .where((s) => state.queue.any((q) => q.videoId == s.videoId))
          .toList();
    }

    // If first item in the queue changed due to shuffle, cancel active/preloaded crossfade
    final newFirst = newQueue.isNotEmpty ? newQueue.first.videoId : null;
    if (prevFirst != newFirst) {
      _crossfadeEngine.cancelCrossfade();
      _preloadedNextSongId = null;
      _hasEagerPreloaded = false;
      _pendingCrossfadeSong = null;
      _pendingLoopQueue = null;
      _isCrossfadePending = false;
    }

    state = state.copyWith(isShuffled: newShuffled, queue: newQueue);
    _savePlaybackState(force: true);

    // Report to OS
    _handler.setShuffleMode(
      newShuffled
          ? AudioServiceShuffleMode.all
          : AudioServiceShuffleMode.none,
    );
  }

  void toggleRepeat() {
    final next = switch (state.repeatMode) {
      RepeatMode.off => RepeatMode.all,
      RepeatMode.all => RepeatMode.one,
      RepeatMode.one => RepeatMode.off,
    };

    // Changing repeat mode changes which song plays next — cancel pending crossfade
    _crossfadeEngine.cancelCrossfade();
    _preloadedNextSongId = null;
    _hasEagerPreloaded = false;
    _pendingCrossfadeSong = null;
    _pendingLoopQueue = null;
    _isCrossfadePending = false;

    var newQueue = state.queue;
    var newBaseQueue = state.baseQueue;

    // When turning on repeat queue, ensure the currently playing song is in the queue
    // so it doesn't get lost when the queue loops around.
    if (next == RepeatMode.all && state.currentSong != null) {
      if (!newBaseQueue.any((s) => s.videoId == state.currentSong!.videoId)) {
        newBaseQueue = [...newBaseQueue, state.currentSong!];
        newQueue = [...newQueue, state.currentSong!];
      }
    }

    state = state.copyWith(repeatMode: next, queue: newQueue, baseQueue: newBaseQueue);
    _savePlaybackState(force: true);

    // Report to OS
    _handler.setRepeatMode(switch (next) {
      RepeatMode.off => AudioServiceRepeatMode.none,
      RepeatMode.all => AudioServiceRepeatMode.all,
      RepeatMode.one => AudioServiceRepeatMode.one,
    });
    
    // Natively loop the current track if RepeatMode.one
    _crossfadeEngine.primaryPlayer.setPlaylistMode(
        next == RepeatMode.one ? PlaylistMode.single : PlaylistMode.none);
    _crossfadeEngine.crossfadePlayer.setPlaylistMode(
        next == RepeatMode.one ? PlaylistMode.single : PlaylistMode.none);
  }

  // ── Playback controls ──────────────────────────────────────────────────────
  // Port of togglePlay (line 912) and seek (line 924).

  void togglePlay() {
    if (state.currentSong == null) return;
    
    if (ref.read(sleepTimerProvider).isExpired) {
      ref.read(sleepTimerProvider.notifier).cancelTimer();
    }

    // Restored session: media hasn't been opened in player yet — open & seek on first Play.
    if (_needsRestoreOpen) {
      _needsRestoreOpen = false;
      playSong(
        state.currentSong!,
        initialPosition: state.progress,
        isResume: true,
        isManual: true,
      );
      return;
    }
    
    final player = _crossfadeEngine.primaryPlayer;
    if (player.state.playing) {
      player.pause();
      _savePlaybackState(force: true);
    } else {
      _handler.requestAudioFocus().then((_) {
        // Double check that the player hasn't swapped/been destroyed while waiting
        if (state.currentSong != null && _crossfadeEngine.primaryPlayer == player) {
          player.play();
        }
      });
    }
  }

  void pause() {
    if (state.currentSong == null) return;
    _crossfadeEngine.cancelCrossfade();
    _crossfadeEngine.primaryPlayer.pause();
    _savePlaybackState(force: true);
  }

  void seek(Duration position) {
    if (!_needsRestoreOpen) {
      _crossfadeEngine.primaryPlayer.seek(position);
    }
    state = state.copyWith(progress: position);
    _savePlaybackState(force: true);
  }

  // ── Crossfade trigger ──────────────────────────────────────────────────────

  Future<void> _preloadNextSong() async {

    Song? nextSong;
    if (state.repeatMode == RepeatMode.one) {
      nextSong = state.currentSong;
    } else if (state.queue.isNotEmpty) {
      nextSong = state.queue.first;
    } else if (state.repeatMode == RepeatMode.all && state.baseQueue.isNotEmpty) {
      nextSong = (state.isShuffled ? ([...state.baseQueue]..shuffle()) : state.baseQueue).first;
    }

    if (nextSong == null || nextSong.videoId.isEmpty) return;
    if (_preloadedNextSongId == nextSong.videoId) return;

    final targetId = nextSong.videoId;
    if (_isPreloadingNext && _preloadedNextSongId == targetId) return;

    _isPreloadingNext = true;
    _preloadedNextSongId = targetId;
    
    try {
      final downloads = ref.read(downloadProvider.notifier);
      final settings = ref.read(settingsProvider);
      final streamQuality = settings.dataSaverMode ? 'low' : settings.streamingQuality;
      String? localPath;
      String? streamUrl;
      
      if (await downloads.isDownloaded(nextSong.videoId)) {
        localPath = await downloads.getFilePath(nextSong.videoId);
      } else {
        streamUrl = await StreamExtractor.getAudioStreamUrl(
                nextSong.videoId, quality: streamQuality)
            .timeout(const Duration(seconds: 15));
      }

      final success = await _crossfadeEngine.prepareCrossfade(
        nextUrl: streamUrl,
        localFilePath: localPath,
      );

      if (!success && _preloadedNextSongId == targetId) {
        _preloadedNextSongId = null;
      }
    } catch (_) {
      if (_preloadedNextSongId == targetId) {
        _preloadedNextSongId = null;
      }
    } finally {
      if (_preloadedNextSongId == targetId) {
        _isPreloadingNext = false;
      }
    }
  }

  Future<void> _triggerCrossfade(int fadeSeconds) async {
    final myGen = _loadGeneration;

    // Snapshot the target song at trigger time
    Song? nextSong;
    List<Song>? loopQueue;
    if (state.repeatMode == RepeatMode.one) {
      nextSong = state.currentSong;
    } else if (state.queue.isNotEmpty) {
      nextSong = state.queue.first;
    } else if (state.repeatMode == RepeatMode.all &&
        state.baseQueue.isNotEmpty) {
      final playlistBase = state.baseQueue.where((s) => s.playlistId != '__suggested__').toList();
      if (playlistBase.isNotEmpty) {
        var rebuilt = state.isShuffled
            ? ([...playlistBase]..shuffle())
            : [...playlistBase];
        nextSong = rebuilt.first;
        loopQueue = rebuilt.sublist(1);
      }
    }

    if (nextSong == null || nextSong.videoId.isEmpty) return;

    // Set pending flag immediately so _onTrackEnded backs off during async work
    _isCrossfadePending = true;
    _pendingLoopQueue = loopQueue;

    String? localPath;
    String? streamUrl;

    if (_preloadedNextSongId != nextSong.videoId) {
      // Fallback: extract inline if preload didn't finish or song changed
      final downloads = ref.read(downloadProvider.notifier);
      final settings = ref.read(settingsProvider);
      final streamQuality = settings.dataSaverMode ? 'low' : settings.streamingQuality;
      try {
        if (await downloads.isDownloaded(nextSong.videoId)) {
          localPath = await downloads.getFilePath(nextSong.videoId);
        } else {
          streamUrl = await StreamExtractor.getAudioStreamUrl(
                  nextSong.videoId, quality: streamQuality)
              .timeout(const Duration(seconds: 15));
        }
      } catch (e) {
        debugPrint('[AudioProvider] Crossfade fallback extraction failed: $e');
        StreamExtractor.invalidateCache(nextSong.videoId);
        if (_loadGeneration == myGen) {
          _isCrossfadePending = false;
          _pendingLoopQueue = null;
          playNext();
        }
        return;
      }
    }

    _preloadedNextSongId = null;

    if (_loadGeneration != myGen) {
      _isCrossfadePending = false;
      _pendingLoopQueue = null;
      return;
    }

    // If removeFromQueue or reorderQueue cancelled us during the async gap,
    // _isCrossfadePending will have been cleared — abort immediately.
    if (!_isCrossfadePending) {
      debugPrint('[AudioProvider] Crossfade was cancelled during extraction — aborting.');
      _pendingLoopQueue = null;
      return;
    }

    // ── Post-async guard: re-verify the target is still the next song ──
    // The queue may have changed (e.g. replaceQueue or swipe removal) while we were awaiting.
    // For repeat-all with an empty queue, the target was derived from baseQueue
    // (which can't be mutated via queue UI), so trust original only if queue is STILL empty.
    Song? liveNext;
    if (state.repeatMode == RepeatMode.one) {
      liveNext = state.currentSong;
    } else if (state.queue.isNotEmpty) {
      liveNext = state.queue.first;
    } else if (state.repeatMode == RepeatMode.all && state.baseQueue.isNotEmpty && state.queue.isEmpty) {
      liveNext = nextSong; // baseQueue loop — trust original target only if queue is still empty
    }
    if (liveNext == null || liveNext.videoId != nextSong.videoId) {
      debugPrint('[AudioProvider] Crossfade target changed during extraction — aborting crossfade.');
      _isCrossfadePending = false;
      _pendingLoopQueue = null;
      return;
    }

    try {
      final success = await _crossfadeEngine.startCrossfade(
        fadeDuration: fadeSeconds,
        nextUrl: streamUrl,
        localFilePath: localPath,
      );

      if (_loadGeneration != myGen) return;

      if (success) {
        _pendingCrossfadeSong = nextSong;
        // Metadata update is deferred to onMidpointReached (50% of fade)
      } else {
        _pendingLoopQueue = null;
        if (_loadGeneration == myGen) playNext();
      }
    } catch (e) {
      debugPrint('[AudioProvider] startCrossfade threw: $e');
      _pendingLoopQueue = null;
      if (_loadGeneration == myGen) playNext();
    } finally {
      if (_loadGeneration == myGen) {
        _isCrossfadePending = false;
      }
    }
  }

  Song? _pendingCrossfadeSong;
  List<Song>? _pendingLoopQueue;
  
  /// Set to true as soon as _triggerCrossfade begins extracting/loading,
  /// to prevent _onTrackEnded from firing playNext() during the async gap.
  bool _isCrossfadePending = false;

  /// Called at the 50% midpoint of the crossfade volume ramp.
  /// Both songs are equally audible here — the ideal moment to switch everything to Song B.
  void _onCrossfadeMidpoint() {
    final nextSong = _pendingCrossfadeSong;
    if (nextSong == null) return;

    // Guard: if the user removed the crossfade target from the queue since
    // the crossfade started, abort — cancel the fade and stay on current song.
    // (removeFromQueue already called cancelCrossfade, so audio is sorted;
    //  we just need to make sure we don't flip metadata.)
    final liveQueueFirstId = state.queue.isNotEmpty ? state.queue.first.videoId : null;
    final isRepeatOne = state.repeatMode == RepeatMode.one;
    final isRepeatAllLoop = state.repeatMode == RepeatMode.all && _pendingLoopQueue != null && state.queue.isEmpty;

    if (!isRepeatOne && !isRepeatAllLoop && liveQueueFirstId != nextSong.videoId) {
      debugPrint('[AudioProvider] Crossfade midpoint: target song no longer at queue[0] — discarding metadata flip.');
      _pendingCrossfadeSong = null;
      _pendingLoopQueue = null;
      return;
    }

    // Derive the remaining queue from LIVE state (not the stale snapshot) so
    // that any removals/reorders since crossfade started are reflected correctly.
    final remainingQueue = isRepeatOne
        ? state.queue
        : isRepeatAllLoop
            ? (_pendingLoopQueue ?? <Song>[])
            : (state.queue.isNotEmpty ? state.queue.sublist(1) : <Song>[]);
    _pendingLoopQueue = null;

    // Song B player reference (still crossfadePlayer until swap completes at t=end)
    final songBPlayer = _crossfadeEngine.crossfadePlayer;

    // Reset so Song B triggers its own eager preload for Song C at t=5s.
    _hasEagerPreloaded = false;

    // 1. Re-attach position/duration/state listeners to Song B
    //    so the progress bar and isLoading/isPlaying UI reflect Song B.
    _attachPlayerListeners(songBPlayer);

    // 2. Tell the OS handler to report Song B's position on the lock screen.
    _handler.setPrimaryPlayer(songBPlayer);

    // 3. Sync duration & progress from Song B right now.
    _statsThresholdReached = false;
    if (!isRepeatOne && _userQueueCount > 0) _userQueueCount--;
    final updatedHistory = (!isRepeatOne && state.currentSong != null)
        ? ([state.currentSong!, ...state.history].length > 50
            ? [state.currentSong!, ...state.history].sublist(0, 50)
            : [state.currentSong!, ...state.history])
        : state.history;
    state = state.copyWith(
      currentSong: nextSong,
      clearContextPlaylistId: nextSong.playlistId == '__suggested__',
      isPlaying: true,
      queue: remainingQueue,
      history: updatedHistory,
      duration: songBPlayer.state.duration,
      progress: songBPlayer.state.position,
    );
    _savePlaybackState(force: true);

    // 4. Update notification artwork/title and liked state.
    _updateMediaItem(nextSong);
    final isLiked = ref.read(playlistProvider.notifier).isLiked(nextSong.videoId);
    _handler.updateLikedState(isLiked);
  }

  /// Called by CrossfadeEngine when the crossfade volume ramp completes and
  /// players are swapped. All metadata and listeners were already moved to
  /// Song B at the midpoint, so this just does final cleanup.
  void _onCrossfadeSwapComplete(Player newPrimary) {
    // If the midpoint was aborted (e.g. song removed mid-fade), _pendingCrossfadeSong
    // is null — don't re-attach listeners to avoid polluting a cancelled transition.
    if (_pendingCrossfadeSong == null) {
      return;
    }

    // Re-attach to the now-official primary player (same object as crossfadePlayer
    // at midpoint, but engine has swapped references — safe to re-attach).
    _attachPlayerListeners(newPrimary);
    _handler.setPrimaryPlayer(newPrimary);

    _pendingCrossfadeSong = null;
    _pendingLoopQueue = null;
  }

  // ── Watch-next queue fetching ──────────────────────────────────────────────

  /// Fetch watch-next suggestions and add to queue (non-blocking).
  /// Mirrors lines 752-765 of AudioContext.jsx.
  Future<void> _fetchWatchNext(String videoId) async {
    final currentGen = _loadGeneration;
    try {
      final tracks = await _musicApi.getWatchNext(videoId);
      if (_loadGeneration != currentGen) return; // Discard if generation changed
      
      if (tracks.isNotEmpty) {
        // Filter out current song if it happens to be the first search result seed
        final filtered = state.currentSong != null 
            ? tracks.where((t) => t.videoId != state.currentSong!.videoId).toList() 
            : tracks;
        
        final currentQueueIds = state.queue.map((s) => s.videoId).toSet();
        final newTracks = filtered
            .where((t) => !currentQueueIds.contains(t.videoId))
            .map((t) => t.copyWith(playlistId: '__suggested__'))
            .toList();

        if (newTracks.isNotEmpty) {
          state = state.copyWith(
            queue: [...state.queue, ...newTracks],
            baseQueue: [...state.baseQueue, ...newTracks],
          );
          _savePlaybackState(force: true);
        }
      }
    } catch (_) {
      // Watch-next fetch failed silently
    }
  }

  /// Fetch watch-next and immediately play the first result.
  /// Mirrors lines 803-834 of AudioContext.jsx.
  Future<void> _fetchWatchNextAndPlayFirst(String videoId) async {
    try {
      final tracks = await _musicApi.getWatchNext(videoId);
      if (tracks.isNotEmpty) {
        final suggestedTracks = tracks.map((t) => t.copyWith(playlistId: '__suggested__')).toList();
        final first = suggestedTracks.first;
        final rest = suggestedTracks.sublist(1);
        state = state.copyWith(queue: rest);
        playSong(first);
      } else {
        state = state.copyWith(isPlaying: false, progress: Duration.zero);
        _crossfadeEngine.primaryPlayer.stop();
      }
    } catch (_) {
      state = state.copyWith(isPlaying: false, progress: Duration.zero);
      _crossfadeEngine.primaryPlayer.stop();
    }
  }

  // ── Media notification helpers ─────────────────────────────────────────────

  void _updateMediaItem(Song song) {
    Uri? artUri;
    if (song.thumbnail.isNotEmpty) {
      if (!song.thumbnail.startsWith('http')) {
        artUri = Uri.file(song.thumbnail);
      } else {
        final artUrl = ThumbnailUtils.getHighRes(song.thumbnail, size: 800);
        artUri = Uri.parse(artUrl);
      }
    }

    _handler.updateMediaItem(MediaItem(
      id: song.videoId,
      title: song.title,
      artist: song.artist,
      album: song.album,
      duration: song.duration > 0
          ? Duration(seconds: song.duration)
          : null,
      artUri: artUri,
    ));
  }

  void _updateMediaItemDuration(Duration duration) {
    final current = state.currentSong;
    if (current == null) return;
    
    // Ignore rapid Duration.zero updates during track transitions
    // if we already know the song has a valid length.
    if (duration == Duration.zero && current.duration > 0) return;
    
    Uri? artUri;
    if (current.thumbnail.isNotEmpty) {
      if (!current.thumbnail.startsWith('http')) {
        artUri = Uri.file(current.thumbnail);
      } else {
        final artUrl = ThumbnailUtils.getHighRes(current.thumbnail, size: 800);
        artUri = Uri.parse(artUrl);
      }
    }

    _handler.updateMediaItem(MediaItem(
      id: current.videoId,
      title: current.title,
      artist: current.artist,
      album: current.album,
      duration: duration,
      artUri: artUri,
    ));
  }

  // ── Stats ──────────────────────────────────────────────────────────────────

  Future<void> _reportStats() async {
    final song = state.currentSong;
    if (song == null) return;
    final auth = ref.read(authProvider.notifier);
    final secondsListened = state.progress.inSeconds;

    // Convert local cover paths or letterboxed ytimg URLs back to clean square art for Firestore
    String coverUrl = song.thumbnail;
    final needsCoverResolve = song.thumbnail.isNotEmpty &&
        (!song.thumbnail.startsWith('http') ||
            song.thumbnail.contains('ytimg.com/vi/'));
    if (needsCoverResolve) {
      String? resolvedThumb;
      try {
        final prefs = await SharedPreferences.getInstance();
        final raw = prefs.getString('pulse_remote_thumbs');
        final map = raw != null && raw.isNotEmpty
            ? Map<String, dynamic>.from(jsonDecode(raw) as Map)
            : <String, dynamic>{};
        final cachedThumb = map[song.videoId]?.toString();
        if (cachedThumb != null &&
            cachedThumb.startsWith('http') &&
            !cachedThumb.contains('ytimg.com/vi/')) {
          resolvedThumb = cachedThumb;
        }

        // Resolve clean square art from YouTube Music search (Title + Artist returns square art)
        if (resolvedThumb == null || resolvedThumb.isEmpty) {
          final query = '${song.title} ${song.artist}'.trim();
          var results = query.isNotEmpty
              ? await _musicApi.searchSongs(query)
              : <Song>[];
          if (results.isEmpty && song.videoId.isNotEmpty) {
            results = await _musicApi.searchSongs(song.videoId);
          }
          Song? match;
          for (final s in results) {
            if (s.videoId == song.videoId &&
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
            resolvedThumb = ThumbnailUtils.getHighRes(match.thumbnail, size: 500);
            map[song.videoId] = resolvedThumb;
            await prefs.setString('pulse_remote_thumbs', jsonEncode(map));
          }
        }
      } catch (_) {}

      coverUrl = (resolvedThumb != null && resolvedThumb.startsWith('http'))
          ? resolvedThumb
          : (song.thumbnail.startsWith('http')
              ? song.thumbnail
              : 'https://i.ytimg.com/vi/${song.videoId}/hqdefault.jpg');
    }

    auth.updatePlaybackStats(
      videoId: song.videoId,
      secondsListened: secondsListened,
      title: song.title,
      artist: song.artist,
      cover: coverUrl,
    );
  }

  // ── Playback State Persistence ─────────────────────────────────────────────

  Future<void> _savePlaybackState({bool force = false}) async {
    final current = state.currentSong;
    if (current == null) return;

    final now = DateTime.now();
    if (!force && now.difference(_lastSaveTime).inSeconds < 4) return;
    _lastSaveTime = now;

    try {
      final prefs = await SharedPreferences.getInstance();
      final payload = <String, dynamic>{
        'currentSong': current.toJson(),
        'progressMs': state.progress.inMilliseconds,
        'durationMs': state.duration.inMilliseconds,
        'queue': state.queue.map((s) => s.toJson()).toList(),
        'baseQueue': state.baseQueue.map((s) => s.toJson()).toList(),
        'history': state.history.map((s) => s.toJson()).toList(),
        'userQueueCount': _userQueueCount,
        'isShuffled': state.isShuffled,
        'repeatMode': state.repeatMode.name,
        'contextPlaylistId': state.contextPlaylistId,
      };
      await prefs.setString(_playbackCacheKey, jsonEncode(payload));
    } catch (e) {
      debugPrint('[AudioProvider] Save playback state failed: $e');
    }
  }

  Future<void> _restorePlaybackState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_playbackCacheKey);
      if (raw == null || raw.isEmpty) return;

      // Do not overwrite if user already started playing a song during boot
      if (state.currentSong != null) return;

      final data = jsonDecode(raw) as Map<String, dynamic>;
      final currentJson = data['currentSong'];
      if (currentJson is! Map<String, dynamic>) return;

      final restoredSong = Song.fromJson(currentJson);
      if (restoredSong.videoId.isEmpty) return;

      List<Song> parseList(dynamic list) {
        if (list is! List) return const [];
        return list
            .whereType<Map<String, dynamic>>()
            .map(Song.fromJson)
            .where((s) => s.videoId.isNotEmpty)
            .toList();
      }

      final queue = parseList(data['queue']);
      final baseQueue = parseList(data['baseQueue']);
      final history = parseList(data['history']);

      final durationMs = (data['durationMs'] as num?)?.toInt() ?? 0;
      final rawProgressMs = (data['progressMs'] as num?)?.toInt() ?? 0;
      final maxSeekMs = durationMs > 1000 ? durationMs - 1000 : durationMs;
      final clampedProgressMs =
          maxSeekMs > 0 ? rawProgressMs.clamp(0, maxSeekMs) : rawProgressMs.clamp(0, 1 << 30);

      final repeatStr = data['repeatMode']?.toString();
      final repeatMode = RepeatMode.values.firstWhere(
        (m) => m.name == repeatStr,
        orElse: () => RepeatMode.off,
      );

      final savedUserQueueCount = (data['userQueueCount'] as num?)?.toInt() ?? 0;
      _userQueueCount = savedUserQueueCount.clamp(0, queue.length);
      _needsRestoreOpen = true;

      final restoredDuration = durationMs > 0
          ? Duration(milliseconds: durationMs)
          : Duration(seconds: restoredSong.duration);
      final restoredProgress = Duration(milliseconds: clampedProgressMs);

      state = state.copyWith(
        currentSong: restoredSong,
        contextPlaylistId: data['contextPlaylistId']?.toString(),
        isPlaying: false,
        isLoading: false,
        progress: restoredProgress,
        duration: restoredDuration,
        queue: queue,
        baseQueue: baseQueue,
        history: history,
        isShuffled: data['isShuffled'] == true,
        repeatMode: repeatMode,
      );

      _crossfadeEngine.primaryPlayer.setPlaylistMode(
          repeatMode == RepeatMode.one ? PlaylistMode.single : PlaylistMode.none);
      _crossfadeEngine.crossfadePlayer.setPlaylistMode(
          repeatMode == RepeatMode.one ? PlaylistMode.single : PlaylistMode.none);

      _updateMediaItem(restoredSong);
      if (restoredDuration > Duration.zero) {
        _updateMediaItemDuration(restoredDuration);
      }
      final isLiked = ref.read(playlistProvider.notifier).isLiked(restoredSong.videoId);
      _handler.updateLikedState(isLiked);
    } catch (e) {
      debugPrint('[AudioProvider] Restore playback state failed: $e');
    }
  }

  // ── Cleanup ────────────────────────────────────────────────────────────────

  void _dispose() {
    _savePlaybackState(force: true);
    _lifecycleListener?.dispose();
    _positionSub?.cancel();
    _durationSub?.cancel();
    _playingSub?.cancel();
    _bufferingSub?.cancel();
    _crossfadeEngine.dispose();
    _handler.dispose();
    WakelockManager().setPlaying(false);
  }
}

// ── Provider Registration ───────────────────────────────────────────────────

final audioProvider = NotifierProvider<AudioNotifier, AudioState>(
  AudioNotifier.new,
);

/// Provider for the PulseAudioHandler singleton (initialized in main.dart).
final audioHandlerProvider = Provider<PulseAudioHandler>((ref) {
  throw UnimplementedError(
    'audioHandlerProvider must be overridden with the initialized PulseAudioHandler',
  );
});
