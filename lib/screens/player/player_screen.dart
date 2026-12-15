import 'dart:async';
import 'dart:io';
import 'dart:ui';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:go_router/go_router.dart';
import '../../providers/player_overlay_provider.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/thumbnail_utils.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/toast_utils.dart';
import '../../data/api/music_api.dart';
import '../../data/models/song.dart';
import '../../providers/audio_provider.dart' hide RepeatMode;
import '../../providers/audio_provider.dart' as ap show RepeatMode;
import '../../providers/playlist_provider.dart';
import '../../providers/download_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/sleep_timer_provider.dart';
import 'widgets/equalizer_sheet.dart';
import 'widgets/sleep_timer_sheet.dart';
import '../../widgets/song_action_sheet.dart';
import '../../widgets/song_tile.dart';
import 'package:pulse/l10n/generated/app_localizations.dart';

/// Full-screen player — port of PlayerView.jsx.
/// Album art with lyrics flip, seek bar, main controls, up-next queue.
class PlayerScreen extends ConsumerStatefulWidget {
  const PlayerScreen({super.key});

  @override
  ConsumerState<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends ConsumerState<PlayerScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _flipController;
  double _flipDirection = 1.0;
  double _dragStartFlipValue = 0.0;
  double _dragDeltaX = 0.0;

  // FIX 1: ValueNotifier instead of setState for sheet extent
  // Prevents full Scaffold rebuild on every drag pixel
  final _sheetExtentNotifier = ValueNotifier<double>(0.08);
  final _sheetController = DraggableScrollableController();

  // Lyrics
  String _lyricsState = 'idle'; // idle | loading | loaded | error | not-found
  List<_LyricLine>? _parsedLines;
  final _lyricsScrollController = ScrollController();
  final _musicApi = MusicApi();
  final Map<int, GlobalKey> _lyricKeys = {};
  int _lastAutoScrolledIndex = -1;

  // FIX 6: Lyric user scroll tracking with idle timer
  bool _userScrollingLyrics = false;
  Timer? _scrollIdleTimer;
  int _lastScheduledIndex = -1; // FIX 3: guard against repeated postFrameCallbacks

  @override
  void initState() {
    super.initState();
    _flipController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );

    _sheetExtentNotifier.addListener(() {
      final isOpen = _sheetExtentNotifier.value > 0.12;
      if (ref.read(playerQueueOpenProvider) != isOpen) {
        Future.microtask(() => ref.read(playerQueueOpenProvider.notifier).state = isOpen);
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      FocusManager.instance.primaryFocus?.unfocus();
      final song = ref.read(audioProvider).currentSong;
      if (song != null) {
        _fetchLyricsIfNeeded(song);
      }
    });
  }

  void _onLyricsScroll() {
    _scrollIdleTimer?.cancel();
    if (!_userScrollingLyrics && mounted) {
      setState(() => _userScrollingLyrics = true);
    } else {
      _userScrollingLyrics = true;
    }
    // Resume auto-scroll 2.5 seconds after user stops scrolling
    _scrollIdleTimer = Timer(const Duration(milliseconds: 2500), () {
      if (mounted) {
        setState(() {
          _userScrollingLyrics = false;
          _lastAutoScrolledIndex = -1; // force re-scroll to active line
        });
      }
    });
  }

  void _resumeLyricsSync(int activeIndex) {
    _scrollIdleTimer?.cancel();
    setState(() {
      _userScrollingLyrics = false;
      _lastAutoScrolledIndex = -1;
      _lastScheduledIndex = -1;
    });
    if (activeIndex >= 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final key = _lyricKeys[activeIndex];
        if (key?.currentContext != null) {
          Scrollable.ensureVisible(
            key!.currentContext!,
            alignment: 0.5,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
          );
        }
      });
    }
  }

  @override
  void dispose() {
    _flipController.dispose();
    _sheetExtentNotifier.dispose();
    _sheetController.dispose();
    _lyricsScrollController.dispose();
    _scrollIdleTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final audioData = ref.watch(audioProvider.select((a) => (
      song: a.currentSong,
      isPlaying: a.isPlaying,
      isLoading: a.isLoading,
      isShuffled: a.isShuffled,
      repeatMode: a.repeatMode,
      queue: a.queue,
    )));
    final song = audioData.song;
    final accent = Theme.of(context).colorScheme.primary;

    if (song == null) return _buildNoSong(context, accent);

    final screenHeight = MediaQuery.of(context).size.height;
    // Header is roughly 60px. We need at least that much space.
    final minExtent = (65.0 / screenHeight).clamp(0.11, 0.3);
    final maxExtent = (Platform.isWindows || Platform.isLinux || Platform.isMacOS) ? 0.515 : 0.415;

    ref.listen(audioProvider, (prev, next) {
      if (next.currentSong != null && next.currentSong?.videoId != prev?.currentSong?.videoId) {
        _fetchLyricsIfNeeded(next.currentSong!);
      }
    });

    ref.listen(sleepTimerProvider, (prev, next) {
      if (next.isExpired && (prev == null || !prev.isExpired)) {
        ToastUtils.show(context, 'Sleep timer ended');
        ref.read(sleepTimerProvider.notifier).clearExpired();
      }
    });

    final thumb = ThumbnailUtils.getHighRes(song.thumbnail, size: 800);
    // Use a tiny image for the blur to reduce GPU math during transition
    final blurThumb = ThumbnailUtils.getHighRes(song.thumbnail, size: 120);

    // FIX 2: Use .select() so only the Like button rebuilds when liked status changes
    final isLiked = ref.watch(
      playlistProvider.select((state) =>
        state.playlists
            .where((p) => p.name == 'Liked Songs')
            .any((p) => p.songs.any((s) => s.videoId == song.videoId)),
      ),
    );

    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: Stack(
        children: [
          // FIX 4: RepaintBoundary caches the blurred background as its own layer
          // It won't repaint when controls/seek bar update
          if (blurThumb.isNotEmpty)
            Positioned.fill(
              child: RepaintBoundary(
                child: SizedBox.expand(
                  child: _BlurredBackground(thumb: blurThumb),
                ),
              ),
            ),

          // Dark gradient overlay — also wrapped in RepaintBoundary
          Positioned.fill(
            child: RepaintBoundary(
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter, end: Alignment.bottomCenter,
                    colors: [Colors.transparent, AppColors.background.withValues(alpha: 0.85), AppColors.background],
                    stops: const [0.0, 0.5, 1.0],
                  ),
                ),
              ),
            ),
          ),

          // ── Content ──
          // FIX 1: ValueListenableBuilder only rebuilds the Opacity+Scale wrapper,
          // NOT the controls, seek bar, album art, etc.
          ValueListenableBuilder<double>(
            valueListenable: _sheetExtentNotifier,
            builder: (context, sheetExtent, child) {
              final fade = (1.0 - (sheetExtent - 0.11) / 0.29).clamp(0.4, 1.0);
              final scale = (1.0 - ((sheetExtent - 0.11) / 0.29) * 0.1).clamp(0.9, 1.0);
              return SafeArea(
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: () {
                    if (_sheetExtentNotifier.value > 0.11) {
                      _sheetController.animateTo(0.11, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
                    }
                  },
                  child: Opacity(
                    opacity: fade,
                    child: Transform.scale(
                      scale: scale,
                      child: child,
                    ),
                  ),
                ),
              );
            },
            child: Column(
              children: [
                // ── Header ──
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onVerticalDragUpdate: (details) {
                    if (details.primaryDelta! > 5) { // Downward swipe threshold
                      ref.read(playerOverlayProvider.notifier).state = false;
                    }
                  },
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        if (!Platform.isWindows && !Platform.isLinux && !Platform.isMacOS)
                          Align(
                            alignment: Alignment.centerLeft,
                            child: IconButton(
                              onPressed: () => ref.read(playerOverlayProvider.notifier).state = false,
                              icon: const Icon(LucideIcons.chevronDown, size: 28),
                            ),
                          ),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(AppLocalizations.of(context)!.playerAppName,
                                style: TextStyle(
                                    fontSize: 12, fontWeight: FontWeight.w800,
                                    color: Theme.of(context).colorScheme.primary, letterSpacing: 2)),
                            GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => launchUrl(
                                Uri.parse('https://itsashutoshpathak.vercel.app/'),
                                mode: LaunchMode.externalApplication,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Flexible(
                                      child: Text(AppLocalizations.of(context)!.playerMadeWithHeartBy,
                                          style: TextStyle(
                                              fontSize: 9, color: AppColors.textSecondary),
                                          maxLines: 1, overflow: TextOverflow.ellipsis),
                                    ),
                                    Flexible(
                                      child: Text(AppLocalizations.of(context)!.playerAuthorName,
                                          style: TextStyle(
                                              fontSize: 9, fontWeight: FontWeight.bold,
                                              color: Theme.of(context).colorScheme.primary),
                                          maxLines: 1, overflow: TextOverflow.ellipsis),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: Builder(
                            builder: (context) {
                              final isEnabled = ref.watch(settingsProvider).equalizerEnabled;
                              final timerState = ref.watch(sleepTimerProvider);
                              final isTimerActive = timerState.isActive;
                              
                              return Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    onPressed: () {
                                      FocusManager.instance.primaryFocus?.unfocus();
                                      showModalBottomSheet(
                                        useRootNavigator: true, 
                                        context: context,
                                        backgroundColor: Colors.transparent,
                                        builder: (context) => const SleepTimerSheet(),
                                      );
                                    },
                                    icon: Icon(
                                      LucideIcons.moon,
                                      size: 22,
                                      color: isTimerActive ? Theme.of(context).colorScheme.primary : AppColors.textPrimary,
                                    ),
                                  ),
                                  IconButton(
                                    onPressed: () {
                                      // Hide keyboard if it was open on the underlying screen
                                      FocusManager.instance.primaryFocus?.unfocus();
                                      showModalBottomSheet(useRootNavigator: true, 
                                        context: context,
                                        backgroundColor: Colors.transparent,
                                        builder: (context) => const EqualizerSheet(),
                                      );
                                    },
                                    icon: Icon(
                                      LucideIcons.sliders, 
                                      size: 22,
                                      color: isEnabled ? Theme.of(context).colorScheme.primary : AppColors.textPrimary,
                                    ),
                                  ),
                                ],
                              );
                            }
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 0),

                // ── Album Art / Lyrics ──
                Expanded(
                  flex: 8,
                  child: Transform.translate(
                    offset: const Offset(0, -16),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final cardWidth = constraints.maxWidth > 0
                            ? constraints.maxWidth
                            : MediaQuery.of(context).size.width;
                        return GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onHorizontalDragStart: (_) {
                            _flipController.stop();
                            _dragStartFlipValue =
                                _flipController.value >= 0.5 ? 1.0 : 0.0;
                            _dragDeltaX = 0.0;
                          },
                          onHorizontalDragUpdate: (details) {
                            _dragDeltaX += details.delta.dx;
                            if (_dragDeltaX == 0.0) return;
                            final progress =
                                (_dragDeltaX.abs() / (cardWidth * 0.75))
                                    .clamp(0.0, 1.0);
                            if (_dragStartFlipValue == 0.0) {
                              _flipDirection = _dragDeltaX >= 0 ? -1.0 : 1.0;
                              _flipController.value = progress;
                            } else {
                              _flipDirection = _dragDeltaX >= 0 ? 1.0 : -1.0;
                              _flipController.value = 1.0 - progress;
                            }
                          },
                          onHorizontalDragEnd: (details) {
                            final vx = details.primaryVelocity ?? 0.0;
                            final bool targetLyrics;
                            if (vx.abs() > 250) {
                              final forwardFlick =
                                  _dragDeltaX == 0.0 || (vx * _dragDeltaX > 0);
                              targetLyrics = _dragStartFlipValue == 0.0
                                  ? forwardFlick
                                  : !forwardFlick;
                            } else {
                              targetLyrics = _flipController.value >= 0.5;
                            }
                            _flipController.animateTo(
                              targetLyrics ? 1.0 : 0.0,
                              duration: const Duration(milliseconds: 320),
                              curve: Curves.easeOutCubic,
                            );
                          },
                          child: AnimatedBuilder(
                            animation: _flipController,
                            builder: (context, _) {
                              final t = _flipController.value;
                              final showBack = t >= 0.5;
                              final angle = showBack
                                  ? (t - 1.0) * math.pi * _flipDirection
                                  : t * math.pi * _flipDirection;
                              final scale = 1.0 - 0.06 * math.sin(t * math.pi);

                              return Transform.scale(
                                scale: scale,
                                child: Transform(
                                  transform: Matrix4.identity()
                                    ..setEntry(3, 2, 0.0012)
                                    ..rotateY(angle),
                                  alignment: Alignment.center,
                                  child: showBack
                                      ? Consumer(
                                          builder: (context, ref, _) {
                                            final audioState =
                                                ref.watch(audioProvider);
                                            return _buildLyricsView(
                                              audioState,
                                              Theme.of(context)
                                                  .colorScheme
                                                  .primary,
                                              flipProgress: t,
                                            );
                                          },
                                        )
                                      : _buildArtView(
                                          thumb,
                                          song,
                                          Theme.of(context).colorScheme.primary,
                                        ),
                                ),
                              );
                            },
                          ),
                        );
                      },
                    ),
                  ),
                ),

                const SizedBox(height: 8),

                Transform.translate(
                  offset: const Offset(0, -16),
                  child: Column(
                    children: [
                      // ── Song info ──
                      Transform.translate(
                        offset: const Offset(0, -16),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 28),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(song.title,
                                        maxLines: 1, overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                            fontSize: 20, fontWeight: FontWeight.w700,
                                            color: accent)),
                                    const SizedBox(height: 4),
                                    Text(song.artist,
                                        maxLines: 1, overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                            fontSize: 14, color: Colors.white)),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              GestureDetector(
                                onTap: () => ref.read(playlistProvider.notifier).toggleLike(song),
                                child: Icon(
                                  isLiked ? Icons.favorite : Icons.favorite_border, size: 24,
                                  color: isLiked ? accent : Colors.white,
                                ),
                              ),
                              const SizedBox(width: 12),
                              GestureDetector(
                                onTap: () => showModalBottomSheet(useRootNavigator: true, 
                                  context: context,
                                  backgroundColor: Colors.transparent,
                                  isScrollControlled: true,
                                  builder: (_) => SongActionSheet(song: song),
                                ),
                                child: const Icon(LucideIcons.moreVertical,
                                    size: 24, color: Colors.white),
                              ),
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(height: 8),

                      // ── Seek bar ──
                      const _SeekBar(),

                      const SizedBox(height: 8),

                      // ── Controls ──
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            GestureDetector(
                              onTap: () => ref.read(audioProvider.notifier).toggleShuffle(),
                              child: Icon(LucideIcons.shuffle, size: 24,
                                  color: audioData.isShuffled ? accent : Colors.white),
                            ),
                            GestureDetector(
                              onTap: () => ref.read(audioProvider.notifier).playPrev(),
                              child: const Icon(Icons.skip_previous, size: 40, color: Colors.white),
                            ),
                            GestureDetector(
                              onTap: () => ref.read(audioProvider.notifier).togglePlay(),
                              child: Container(
                                width: 72, height: 72,
                                decoration: const BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Colors.white,
                                ),
                                child: Center(
                                  child: audioData.isLoading
                                      ? SizedBox(
                                          width: 28, height: 28,
                                          child: CircularProgressIndicator(
                                              strokeWidth: 3, color: accent))
                                      : Icon(
                                          audioData.isPlaying
                                              ? Icons.pause
                                              : Icons.play_arrow,
                                          size: 44, color: Colors.black),
                                ),
                              ),
                            ),
                            GestureDetector(
                              onTap: () => ref.read(audioProvider.notifier).playNext(),
                              child: const Icon(Icons.skip_next, size: 40, color: Colors.white),
                            ),
                            GestureDetector(
                              onTap: () => ref.read(audioProvider.notifier).toggleRepeat(),
                              child: Icon(
                                audioData.repeatMode == ap.RepeatMode.one
                                    ? LucideIcons.repeat1
                                    : LucideIcons.repeat,
                                size: 24,
                                color: audioData.repeatMode != ap.RepeatMode.off
                                    ? accent : Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 2),
                const SizedBox(height: 70),
              ],
            ),
          ),

          // ── Draggable Queue ──
          // FIX 1: Update ValueNotifier instead of calling setState
          NotificationListener<DraggableScrollableNotification>(
            onNotification: (notification) {
              _sheetExtentNotifier.value = notification.extent;
              return true;
            },
            child: DraggableScrollableSheet(
              controller: _sheetController,
              initialChildSize: minExtent,
              minChildSize: minExtent,
              maxChildSize: maxExtent,
              snap: true,
              builder: (context, scrollController) {
                return ValueListenableBuilder<double>(
                  valueListenable: _sheetExtentNotifier,
                  builder: (context, extent, _) {
                    return _buildUpNext(audioData.queue, accent, scrollController, extent, minExtent, maxExtent);
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  // ── Album Art view ──
  Widget _buildArtView(String thumb, Song song, Color accent) {
    return Padding(
      key: const ValueKey('art'),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          // FIX 4: RepaintBoundary on the art itself so it's cached as its own layer
          RepaintBoundary(
            child: Center(
              child: FractionallySizedBox(
                widthFactor: (Platform.isWindows || Platform.isLinux || Platform.isMacOS) ? 0.85 : 1.0,
                child: AspectRatio(
                  aspectRatio: 1,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: Stack(
                    fit: StackFit.expand,
                    children: [
                      thumb.isNotEmpty
                          ? (!thumb.startsWith('http')
                              ? Image.file(File(thumb), fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => Container(color: AppColors.surface))
                              : CachedNetworkImage(
                                  imageUrl: thumb, fit: BoxFit.cover,
                                  errorWidget: (_, __, ___) =>
                                      Container(color: AppColors.surface)))
                          : Container(color: AppColors.surface),

                      // FIX 5: Only the download overlay uses a Consumer — avoids
                      // rebuilding the whole art view when other songs are downloading
                      Consumer(
                        builder: (context, ref, _) {
                          final downloads = ref.watch(downloadProvider);
                          final isDownloading = downloads.activeDownloads.containsKey(song.videoId);
                          if (!isDownloading) return const SizedBox.shrink();
                          final downloadProgress = downloads.activeDownloads[song.videoId]!.progress;
                          return Container(
                            alignment: Alignment.bottomCenter,
                            decoration: const BoxDecoration(color: Colors.black54),
                            child: FractionallySizedBox(
                              heightFactor: downloadProgress.clamp(0.0, 1.0),
                              alignment: Alignment.bottomCenter,
                              child: Container(
                                color: accent.withValues(alpha: 0.4),
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
                ),
              ),
            ),
          ),
          Positioned(
              bottom: 40,
              child: GestureDetector(
                onTap: () {
                  _flipDirection = 1.0;
                  _flipController.animateTo(
                    1.0,
                    duration: const Duration(milliseconds: 420),
                    curve: Curves.easeOutCubic,
                  );
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(LucideIcons.music2, size: 12, color: accent),
                      const SizedBox(width: 4),
                      Text(AppLocalizations.of(context)!.playerSwipeForLyrics,
                          style: TextStyle(fontSize: 11, color: Colors.white70)),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ── Lyrics view ──
  Widget _buildLyricsView(
    AudioState audio,
    Color accent, {
    double flipProgress = 1.0,
  }) {
    final activeIndex = _findActiveLineIndex(audio.progress.inMilliseconds / 1000.0);
    final hasSyncedLines = _parsedLines?.any((l) => l.time != null) ?? false;
    // Dissolve the card outline into the blurred player background as the flip settles.
    final blend = ((flipProgress - 0.5) * 2.0).clamp(0.0, 1.0);

    // FIX 3 + FIX 6: Only schedule postFrameCallback when index actually changes
    // AND only auto-scroll when the user isn't manually scrolling
    if (activeIndex >= 0 && activeIndex != _lastScheduledIndex) {
      _lastScheduledIndex = activeIndex;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_userScrollingLyrics) return; // user is reading, don't interrupt
        if (activeIndex != _lastAutoScrolledIndex) {
          _lastAutoScrolledIndex = activeIndex;
          final key = _lyricKeys[activeIndex];
          if (key != null && key.currentContext != null) {
            Scrollable.ensureVisible(
              key.currentContext!,
              alignment: 0.5,
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOut,
            );
          }
        }
      });
    }

    return Padding(
      key: const ValueKey('lyrics'),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Center(
        child: FractionallySizedBox(
          widthFactor: (Platform.isWindows || Platform.isLinux || Platform.isMacOS) ? 0.85 : 1.0,
          child: Container(
            width: double.infinity,
            height: double.infinity,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              color: Colors.black.withValues(alpha: 0.28 * (1.0 - blend)),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.08 * (1.0 - blend)),
                width: 1,
              ),
            ),
            child: _lyricsState == 'loading'
                ? Center(child: CircularProgressIndicator(color: accent))
                : _lyricsState == 'error' || _parsedLines == null || _parsedLines!.isEmpty
                    ? Center(child: Text(AppLocalizations.of(context)!.playerNoLyrics, style: const TextStyle(color: Colors.white70)))
                    : Stack(
                        alignment: Alignment.bottomCenter,
                        children: [
                          ShaderMask(
                            shaderCallback: (bounds) => const LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.transparent,
                                Colors.white,
                                Colors.white,
                                Colors.transparent,
                              ],
                              stops: [0.0, 0.08, 0.90, 1.0],
                            ).createShader(bounds),
                            blendMode: BlendMode.dstIn,
                            child: NotificationListener<UserScrollNotification>(
                              onNotification: (notification) {
                                if (notification.direction != ScrollDirection.idle) {
                                  _onLyricsScroll();
                                }
                                return false;
                              },
                              child: SingleChildScrollView(
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 48),
                                controller: _lyricsScrollController,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: List.generate(_parsedLines!.length, (i) {
                                    _lyricKeys[i] ??= GlobalKey();
                                    final line = _parsedLines![i];
                                    final isActive = i == activeIndex;

                                    final Color lineColor;
                                    if (!hasSyncedLines) {
                                      lineColor = Colors.white.withValues(alpha: 0.85);
                                    } else if (isActive) {
                                      lineColor = accent;
                                    } else if (activeIndex < 0) {
                                      lineColor = Colors.white.withValues(alpha: 0.45);
                                    } else {
                                      final dist = (i - activeIndex).abs();
                                      if (dist == 1) {
                                        lineColor = Colors.white.withValues(alpha: 0.58);
                                      } else if (dist == 2) {
                                        lineColor = Colors.white.withValues(alpha: 0.38);
                                      } else {
                                        lineColor = Colors.white.withValues(alpha: 0.22);
                                      }
                                    }

                                    return GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: line.time != null
                                          ? () {
                                              ref.read(audioProvider.notifier).seek(
                                                    Duration(milliseconds: (line.time! * 1000).round()),
                                                  );
                                            }
                                          : null,
                                      child: Padding(
                                        key: _lyricKeys[i],
                                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                        child: AnimatedScale(
                                          scale: isActive ? 1.10 : 1.0,
                                          duration: const Duration(milliseconds: 240),
                                          curve: Curves.easeOutCubic,
                                          child: AnimatedDefaultTextStyle(
                                            duration: const Duration(milliseconds: 240),
                                            curve: Curves.easeOutCubic,
                                            style: TextStyle(
                                              fontSize: 17,
                                              fontWeight: isActive ? FontWeight.w700 : FontWeight.w600,
                                              color: lineColor,
                                              height: 1.45,
                                            ),
                                            child: Text(
                                              line.text.isEmpty ? '\u00a0' : line.text,
                                              textAlign: TextAlign.center,
                                            ),
                                          ),
                                        ),
                                      ),
                                    );
                                  }),
                                ),
                              ),
                            ),
                          ),
                          if (hasSyncedLines && _userScrollingLyrics && activeIndex >= 0)
                            Positioned(
                              bottom: 14,
                              child: GestureDetector(
                                onTap: () => _resumeLyricsSync(activeIndex),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: Colors.black54,
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                      color: AppColors.glassBorder,
                                      width: 1,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(LucideIcons.music2, size: 12, color: accent),
                                      const SizedBox(width: 5),
                                      const Text(
                                        'Sync',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w500,
                                          color: Colors.white70,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
          ),
        ),
      ),
    );
  }

  int _findActiveLineIndex(double posSeconds) {
    if (_parsedLines == null) return -1;
    for (int i = _parsedLines!.length - 1; i >= 0; i--) {
      if (_parsedLines![i].time != null && posSeconds >= _parsedLines![i].time!) {
        return i;
      }
    }
    return -1;
  }

  // ── Up Next ──
  // Only renders up to 25 songs at a time (sliding window)
  static const int _queueWindowSize = 25;

  Widget _buildUpNext(List<Song> queue, Color accent, ScrollController scrollController, double sheetExtent, double minExtent, double maxExtent) {
    // Sliding window: always show first 25 from the live queue.
    // As songs play they're removed from the front, so this naturally
    // slides forward — no index tracking needed.
    final visibleQueue = queue.length > _queueWindowSize
        ? queue.sublist(0, _queueWindowSize)
        : queue;

    final openFraction = ((sheetExtent - minExtent) / (maxExtent - minExtent)).clamp(0.0, 1.0);
    final double blurValue = openFraction * 24.0;

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        color: Colors.transparent,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        child: BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: blurValue > 0.0 ? blurValue : 0.001,
            sigmaY: blurValue > 0.0 ? blurValue : 0.001,
          ),
          child: Container(
            decoration: BoxDecoration(
              color: const Color(0xFF0F0F0F).withValues(alpha: openFraction * 0.24),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              border: Border.all(
                color: Colors.white.withValues(alpha: openFraction * 0.12),
                width: 1,
              ),
            ),
            child: Column(
              children: [
                // ── Static Header & Drag Handle ──
                GestureDetector(
                  onTap: () {
                    _sheetController.animateTo(maxExtent, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
                  },
                  onVerticalDragUpdate: (details) {
                    final newSize = _sheetController.size - details.primaryDelta! / MediaQuery.of(context).size.height;
                    _sheetController.jumpTo(newSize.clamp(minExtent, maxExtent));
                  },
                  onVerticalDragEnd: (details) {
                    if (details.primaryVelocity! < -300 || _sheetController.size > minExtent + 0.09) {
                      _sheetController.animateTo(maxExtent, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
                    } else {
                      _sheetController.animateTo(minExtent, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
                    }
                  },
                  child: Container(
                    color: Colors.transparent, // catches gestures
                    width: double.infinity,
                    padding: const EdgeInsets.only(top: 12, bottom: 12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 40, height: 4,
                          decoration: BoxDecoration(
                            color: Colors.white24,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Center(
                          child: Text(
                            AppLocalizations.of(context)!.playerUpNext,
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: accent),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // ── Scrollable Queue List ──
                Expanded(
                  child: Opacity(
                    opacity: ((sheetExtent - 0.11) / 0.12).clamp(0.0, 1.0),
                    child: queue.isEmpty
                      ? ListView(
                          controller: scrollController,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 32),
                              child: Center(
                                child: Text(AppLocalizations.of(context)!.playerNoTracksInQueue,
                                    style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
                              ),
                            )
                          ],
                        )
                      : ReorderableListView.builder(
                          scrollController: scrollController,
                          buildDefaultDragHandles: (Platform.isWindows || Platform.isLinux || Platform.isMacOS) ? false : true,
                          padding: const EdgeInsets.only(top: 16, bottom: 32),
                          itemCount: visibleQueue.length,
                          onReorder: (oldIndex, newIndex) {
                            ref.read(audioProvider.notifier).reorderQueue(oldIndex, newIndex);
                          },
                          itemBuilder: (_, i) {
                            final s = visibleQueue[i];
                            return Dismissible(
                              key: ValueKey(s.id),
                              direction: DismissDirection.horizontal,
                              onDismissed: (_) {
                                ref.read(audioProvider.notifier).removeFromQueue(i);
                              },
                              background: ClipRect(
                                child: BackdropFilter(
                                  filter: ImageFilter.blur(sigmaX: 15.0, sigmaY: 15.0),
                                  child: Container(
                                    color: Colors.red.withValues(alpha: 0.1),
                                    alignment: Alignment.centerLeft,
                                    padding: const EdgeInsets.symmetric(horizontal: 20),
                                    child: const Icon(LucideIcons.trash2, color: Colors.white),
                                  ),
                                ),
                              ),
                              secondaryBackground: ClipRect(
                                child: BackdropFilter(
                                  filter: ImageFilter.blur(sigmaX: 15.0, sigmaY: 15.0),
                                  child: Container(
                                    color: Colors.red.withValues(alpha: 0.1),
                                    alignment: Alignment.centerRight,
                                    padding: const EdgeInsets.symmetric(horizontal: 20),
                                    child: const Icon(LucideIcons.trash2, color: Colors.white),
                                  ),
                                ),
                              ),
                              child: SongTile(
                                song: s,
                                onTap: () => ref.read(audioProvider.notifier).playFromQueue(i),
                                onLongPress: () => showModalBottomSheet(useRootNavigator: true, 
                                  context: context,
                                  backgroundColor: Colors.transparent,
                                  isScrollControlled: true,
                                  builder: (_) => SongActionSheet(song: s),
                                ),
                                trailing: ReorderableDragStartListener(
                                  index: i,
                                  child: const Padding(
                                    padding: EdgeInsets.all(8),
                                    child: Icon(LucideIcons.equal,
                                        size: 20, color: AppColors.textSecondary),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNoSong(BuildContext context, Color accent) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            if (!Platform.isWindows && !Platform.isLinux && !Platform.isMacOS)
              Padding(
                padding: const EdgeInsets.all(8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: IconButton(
                    onPressed: () => ref.read(playerOverlayProvider.notifier).state = false,
                    icon: const Icon(LucideIcons.chevronDown, size: 28),
                  ),
                ),
              ),
            Expanded(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(AppLocalizations.of(context)!.playerNoMusicPlaying,
                        style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    Text(AppLocalizations.of(context)!.playerPickAVibe,
                        style: TextStyle(color: AppColors.textSecondary)),
                    const SizedBox(height: 20),
                    if (!(Platform.isWindows || Platform.isLinux || Platform.isMacOS))
                      ElevatedButton(
                        onPressed: () {
                          ref.read(playerOverlayProvider.notifier).state = false;
                          context.go('/');
                        },
                        child: Text(AppLocalizations.of(context)!.playerGoHome),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Lyrics fetching ──
  String? _lastLyricsId;

  void _fetchLyricsIfNeeded(Song song) {
    if (_lastLyricsId == song.videoId) return;
    _lastLyricsId = song.videoId;
    _scrollIdleTimer?.cancel();
    if (mounted) {
      setState(() {
        _lyricsState = 'loading';
        _parsedLines = null;
        _lyricKeys.clear();
        _lastAutoScrolledIndex = -1;
        _lastScheduledIndex = -1;
        _userScrollingLyrics = false;
      });
    }

    _musicApi.getLyricsBySong(song).then((lyrics) {
      if (!mounted || _lastLyricsId != song.videoId) return;
      if (lyrics != null && lyrics.isSynced && lyrics.syncedLines != null) {
        setState(() {
          _parsedLines = lyrics.syncedLines!
              .map((l) => _LyricLine(time: l.timestamp, text: l.text))
              .toList();
          _lyricsState = 'loaded';
        });
      } else if (lyrics != null && lyrics.plainText != null) {
        setState(() {
          _parsedLines = lyrics.plainText!
              .split('\n')
              .map((line) => _LyricLine(time: null, text: line.trim()))
              .toList();
          _lyricsState = 'loaded';
        });
      } else {
        setState(() => _lyricsState = 'not-found');
      }
    }).catchError((_) {
      if (mounted) setState(() => _lyricsState = 'error');
    });
  }
}

class _LyricLine {
  final double? time;
  final String text;
  _LyricLine({this.time, required this.text});
}

// ── Extracted background widget so it never rebuilds with player state ──
// FIX 4: Stateless widget with its own RepaintBoundary layer
class _BlurredBackground extends StatelessWidget {
  final String thumb;
  const _BlurredBackground({required this.thumb});

  @override
  Widget build(BuildContext context) {
    return ImageFiltered(
      imageFilter: ImageFilter.blur(sigmaX: 60, sigmaY: 60),
      child: (!thumb.startsWith('http'))
          ? Image.file(
              File(thumb), fit: BoxFit.cover,
              color: Colors.black.withValues(alpha: 0.5),
              colorBlendMode: BlendMode.darken,
              errorBuilder: (_, __, ___) => Container(color: AppColors.background),
            )
          : CachedNetworkImage(
              imageUrl: thumb, fit: BoxFit.cover,
              color: Colors.black.withValues(alpha: 0.5),
              colorBlendMode: BlendMode.darken,
              errorWidget: (_, __, ___) =>
                  Container(color: AppColors.background),
            ),
    );
  }
}

class _SeekBar extends ConsumerStatefulWidget {
  const _SeekBar();
  @override
  ConsumerState<_SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends ConsumerState<_SeekBar> with TickerProviderStateMixin {
  bool _isDragging = false;
  double _dragProgress = 0;

  AnimationController? _waveController;
  AnimationController? _ampController;
  Animation<double>? _ampAnimation;

  void _ensureControllers() {
    _waveController ??= AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    if (_ampController == null) {
      final amp = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 280),
      );
      amp.addStatusListener((status) {
        if (status == AnimationStatus.dismissed &&
            (_waveController?.isAnimating ?? false)) {
          _waveController?.stop();
        }
      });
      _ampController = amp;
      _ampAnimation = CurvedAnimation(
        parent: amp,
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  void initState() {
    super.initState();
    _ensureControllers();
  }

  @override
  void dispose() {
    _waveController?.dispose();
    _ampController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _ensureControllers();
    final waveController = _waveController!;
    final ampController = _ampController!;
    final ampAnimation = _ampAnimation!;

    final audio = ref.watch(audioProvider);
    final shouldWave = audio.isPlaying && !audio.isLoading;
    if (shouldWave) {
      if (!waveController.isAnimating) waveController.repeat();
      if (ampController.status != AnimationStatus.forward &&
          ampController.status != AnimationStatus.completed) {
        ampController.forward();
      }
    } else {
      if (ampController.status != AnimationStatus.reverse &&
          ampController.status != AnimationStatus.dismissed) {
        ampController.reverse();
      }
    }

    final displayProgress = _isDragging
        ? Duration(milliseconds: _dragProgress.toInt())
        : audio.progress;
    final progressFraction = audio.duration.inMilliseconds > 0
        ? (displayProgress.inMilliseconds / audio.duration.inMilliseconds).clamp(0.0, 1.0)
        : 0.0;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: RepaintBoundary(
        child: Column(
          children: [
            AnimatedBuilder(
              animation: Listenable.merge([waveController, ampAnimation]),
              builder: (context, _) {
                return SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: _isDragging ? 5 : 3,
                    trackShape: _SquigglySliderTrackShape(
                      phase: waveController.value,
                      amplitude: 2.5 * ampAnimation.value,
                    ),
                    thumbShape: _VerticalBarThumbShape(
                      width: _isDragging ? 7.0 : 5.0,
                      height: _isDragging ? 18.0 : 14.0,
                    ),
                  ),
                  child: Slider(
                    value: progressFraction,
                    onChangeStart: (_) => setState(() => _isDragging = true),
                    onChanged: (v) => setState(() => _dragProgress = v * audio.duration.inMilliseconds),
                    onChangeEnd: (v) {
                      setState(() => _isDragging = false);
                      ref.read(audioProvider.notifier).seek(Duration(
                          milliseconds: (v * audio.duration.inMilliseconds).toInt()));
                    },
                  ),
                );
              },
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(formatDuration(displayProgress.inSeconds),
                      style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                  Text(formatDuration(audio.duration.inSeconds),
                      style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SquigglySliderTrackShape extends SliderTrackShape {
  final double phase;
  final double amplitude;

  const _SquigglySliderTrackShape({
    required this.phase,
    required this.amplitude,
  });

  static const _baseTrackShape = RoundedRectSliderTrackShape();

  @override
  Rect getPreferredRect({
    required RenderBox parentBox,
    Offset offset = Offset.zero,
    required SliderThemeData sliderTheme,
    bool isEnabled = false,
    bool isDiscrete = false,
  }) {
    return _baseTrackShape.getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    );
  }

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required TextDirection textDirection,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isDiscrete = false,
    bool isEnabled = false,
    double additionalActiveTrackHeight = 2,
  }) {
    final trackRect = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    );
    if (trackRect.width <= 0) return;

    final canvas = context.canvas;
    final centerY = trackRect.center.dy;
    final strokeWidth = trackRect.height;
    final thumbX = thumbCenter.dx.clamp(trackRect.left, trackRect.right);

    final inactiveColor = sliderTheme.inactiveTrackColor ?? Colors.white24;
    final activeColor = sliderTheme.activeTrackColor ?? Colors.white;

    // Inactive straight track (right of thumb)
    if (thumbX < trackRect.right) {
      final inactivePaint = Paint()
        ..color = inactiveColor
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;
      canvas.drawLine(
        Offset(thumbX, centerY),
        Offset(trackRect.right, centerY),
        inactivePaint,
      );
    }

    // Active track (left of thumb): flowing squiggly wave while playing, flat when paused
    if (thumbX > trackRect.left) {
      final activePaint = Paint()
        ..color = activeColor
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;

      if (amplitude <= 0.05) {
        canvas.drawLine(
          Offset(trackRect.left, centerY),
          Offset(thumbX, centerY),
          activePaint,
        );
      } else {
        const wavelength = 28.0;
        const twoPi = 2.0 * math.pi;
        final phaseShift = phase * twoPi;
        final path = Path();

        double x = trackRect.left;
        double y = centerY + amplitude * math.sin((x - thumbX) / wavelength * twoPi + phaseShift);
        path.moveTo(x, y);

        while (x < thumbX) {
          x = math.min(x + 2.0, thumbX);
          y = centerY + amplitude * math.sin((x - thumbX) / wavelength * twoPi + phaseShift);
          path.lineTo(x, y);
        }
        canvas.drawPath(path, activePaint);
      }
    }
  }
}

class _VerticalBarThumbShape extends SliderComponentShape {
  final double width;
  final double height;

  const _VerticalBarThumbShape({
    this.width = 3.5,
    this.height = 14.0,
  });

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) => Size(width, height);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    final paint = Paint()
      ..color = sliderTheme.thumbColor ?? sliderTheme.activeTrackColor ?? Colors.white
      ..style = PaintingStyle.fill;

    final rect = Rect.fromCenter(center: center, width: width, height: height);
    context.canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(width / 2)),
      paint,
    );
  }
}
