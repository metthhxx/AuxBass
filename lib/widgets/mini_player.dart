import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import '../models/track.dart';
import '../screens/now_playing_screen.dart';
import '../services/audio_player_handler.dart';
import '../services/cover_palette_service.dart';
import '../services/player_settings_service.dart';
import '../theme/app_theme.dart';
import 'now_playing_route.dart';

class MiniPlayer extends StatefulWidget {
  final AudioPlayerHandler audioHandler;

  const MiniPlayer({super.key, required this.audioHandler});

  @override
  State<MiniPlayer> createState() => _MiniPlayerState();
}

class _MiniPlayerState extends State<MiniPlayer> {
  NowPlayingPageRoute<void>? _dragRoute;
  int? _activePointer;
  Offset _dragAccum = Offset.zero;
  bool _verticalLocked = false;
  bool _horizontalLocked = false;
  VelocityTracker? _velocityTracker;
  Duration? _downTimeStamp;
  String? _prewarmedCoverUrl;

  @override
  void initState() {
    super.initState();
    widget.audioHandler.currentTrackNotifier.addListener(_prewarmCoverPalette);
    _prewarmCoverPalette();
  }

  @override
  void dispose() {
    _removePointerRoute();
    widget.audioHandler.currentTrackNotifier.removeListener(_prewarmCoverPalette);
    super.dispose();
  }

  void _removePointerRoute() {
    final pointer = _activePointer;
    if (pointer != null) {
      GestureBinding.instance.pointerRouter.removeRoute(pointer, _handleRoutedPointer);
    }
  }

  void _prewarmCoverPalette() {
    if (!PlayerSettingsService.dynamicThemeNotifier.value) return;
    final url = widget.audioHandler.currentTrackNotifier.value?.fullCoverUrl;
    if (url == null || url == _prewarmedCoverUrl) return;
    _prewarmedCoverUrl = url;
    Future<void>.delayed(const Duration(milliseconds: 250), () {
      if (mounted && PlayerSettingsService.dynamicThemeNotifier.value) {
        CoverPaletteService.get(url);
      }
    });
  }

  void _openPlayer() {
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.of(context).push(
      NowPlayingPageRoute<void>(
        builder: (_) => NowPlayingScreen(audioHandler: widget.audioHandler),
      ),
    );
  }

  void _onPointerDown(PointerDownEvent event) {
    if (_activePointer != null) return;
    _activePointer = event.pointer;
    _dragAccum = Offset.zero;
    _verticalLocked = false;
    _horizontalLocked = false;
    _dragRoute = null;
    _downTimeStamp = event.timeStamp;
    _velocityTracker = VelocityTracker.withKind(event.kind);
    _velocityTracker!.addPosition(event.timeStamp, event.position);
    GestureBinding.instance.pointerRouter.addRoute(event.pointer, _handleRoutedPointer);
  }

  void _handleRoutedPointer(PointerEvent event) {
    if (event.pointer != _activePointer) return;
    if (event is PointerMoveEvent) {
      _onPointerMove(event);
    } else if (event is PointerUpEvent) {
      _onPointerUp(event);
    } else if (event is PointerCancelEvent) {
      _onPointerCancel(event);
    }
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (event.pointer != _activePointer) return;
    _velocityTracker?.addPosition(event.timeStamp, event.position);

    if (_horizontalLocked) return;

    final screenHeight = MediaQuery.sizeOf(context).height;
    if (screenHeight <= 0) return;

    _dragAccum += event.delta;

    if (!_verticalLocked) {
      if (_dragAccum.dx.abs() > kTouchSlop && _dragAccum.dx.abs() > _dragAccum.dy.abs()) {
        _horizontalLocked = true;
        return;
      }
      if (_dragAccum.dy < -8.0 && _dragAccum.dy.abs() >= _dragAccum.dx.abs()) {
        if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
        _verticalLocked = true;
        HapticFeedback.lightImpact();

        double initialProgress = 0.14;
        final box = context.findRenderObject() as RenderBox?;
        if (box != null && box.hasSize) {
          final topY = box.localToGlobal(Offset.zero).dy;
          initialProgress = ((screenHeight - topY) / screenHeight).clamp(0.05, 0.5);
        }

        final route = NowPlayingPageRoute<void>(
          builder: (_) => NowPlayingScreen(audioHandler: widget.audioHandler),
          startAtZero: true,
          initialProgress: initialProgress,
        );
        route.updateDrag(_dragAccum.dy, screenHeight);
        _dragRoute = route;
        Navigator.of(context).push(route);
      }
    } else {
      _dragRoute?.updateDrag(event.delta.dy, screenHeight);
    }
  }

  void _onPointerUp(PointerUpEvent event) {
    if (event.pointer != _activePointer) return;
    _velocityTracker?.addPosition(event.timeStamp, event.position);
    double velocity = _velocityTracker?.getVelocity().pixelsPerSecond.dy ?? 0.0;
    if (velocity == 0.0 && _downTimeStamp != null && _dragAccum.dy < 0) {
      final elapsedSec = (event.timeStamp - _downTimeStamp!).inMicroseconds / 1e6;
      if (elapsedSec > 0.001) {
        velocity = _dragAccum.dy / elapsedSec;
      }
    }
    _finishPointer(velocity);
  }

  void _onPointerCancel(PointerCancelEvent event) {
    if (event.pointer != _activePointer) return;
    final velocity = _verticalLocked ? -120.0 : 0.0;
    _finishPointer(velocity);
  }

  void _finishPointer(double velocityY) {
    _removePointerRoute();
    final route = _dragRoute;
    _activePointer = null;
    _dragRoute = null;
    _dragAccum = Offset.zero;
    _verticalLocked = false;
    _horizontalLocked = false;
    _velocityTracker = null;
    _downTimeStamp = null;
    if (route != null) {
      FocusManager.instance.primaryFocus?.unfocus();
      route.endOpenDrag(velocityY);
    }
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: ValueListenableBuilder<Track?>(
        valueListenable: widget.audioHandler.currentTrackNotifier,
        builder: (context, track, _) {
          if (track == null) return const SizedBox.shrink();

          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 6.0),
            child: Listener(
              behavior: HitTestBehavior.translucent,
              onPointerDown: _onPointerDown,
              child: GestureDetector(
            onHorizontalDragEnd: (details) {
              if (_verticalLocked) return;
              final v = details.primaryVelocity;
              if (v != null) {
                if (v < -200) {
                  HapticFeedback.selectionClick();
                  widget.audioHandler.skipToNext();
                } else if (v > 200) {
                  HapticFeedback.selectionClick();
                  widget.audioHandler.skipToPrevious();
                }
              }
            },
            onTap: _openPlayer,
            child: Container(
              height: 64,
              decoration: BoxDecoration(
                color: AppTheme.bg2,
                borderRadius: BorderRadius.circular(16),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black45,
                    blurRadius: 14,
                    offset: Offset(0, 4),
                  ),
                ],
                border: Border.all(color: AppTheme.bg4),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Stack(
                  children: [
                    // Тонкая полоска прогресса воспроизведения сверху
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: StreamBuilder<Duration>(
                        stream: widget.audioHandler.player.positionStream,
                        builder: (context, snapshot) {
                          final pos = snapshot.data ?? Duration.zero;
                          final total = widget.audioHandler.player.duration ?? Duration(seconds: track.duration);
                          final ratio = total.inMilliseconds > 0
                              ? (pos.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0)
                              : 0.0;

                          return LinearProgressIndicator(
                            value: ratio,
                            minHeight: 2.5,
                            backgroundColor: Colors.transparent,
                            valueColor: const AlwaysStoppedAnimation(AppTheme.accent),
                          );
                        },
                      ),
                    ),

                    // Содержимое мини-плеера
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10.0),
                      child: Row(
                        children: [
                          // Обложка трека с Hero-анимацией (плавный зум в большой плеер)
                          Hero(
                            tag: 'now_playing_cover',
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: SizedBox(
                                width: 46,
                                height: 46,
                                child: track.fullCoverUrl != null
                                    ? CachedNetworkImage(
                                        imageUrl: track.fullCoverUrl!,
                                        fit: BoxFit.cover,
                                        placeholder: (_, __) => Container(
                                          color: AppTheme.bg3,
                                          child: const Icon(Icons.music_note_rounded, size: 22, color: AppTheme.textMuted),
                                        ),
                                        errorWidget: (_, __, ___) => Container(
                                          color: AppTheme.bg3,
                                          child: const Icon(Icons.music_note_rounded, size: 22, color: AppTheme.textMuted),
                                        ),
                                      )
                                    : Container(
                                        color: AppTheme.bg3,
                                        child: const Icon(Icons.music_note_rounded, size: 22, color: AppTheme.textMuted),
                                      ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),

                          // Название и артист
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  track.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  track.artist,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppTheme.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),

                          // Кнопка Play/Pause
                          StreamBuilder<PlayerState>(
                            stream: widget.audioHandler.player.playerStateStream,
                            builder: (context, snapshot) {
                              final isPlaying = snapshot.data?.playing ?? false;
                              return IconButton(
                                icon: Icon(
                                  isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                  color: AppTheme.accentLight,
                                  size: 32,
                                ),
                                // F3: подпись для TalkBack.
                                tooltip: isPlaying ? 'Пауза' : 'Воспроизвести',
                                onPressed: () {
                                  HapticFeedback.selectionClick();
                                  if (isPlaying) {
                                    widget.audioHandler.pause();
                                  } else {
                                    widget.audioHandler.play();
                                  }
                                },
                              );
                            },
                          ),

                          // Кнопка Следующий трек
                          IconButton(
                            icon: const Icon(
                              Icons.skip_next_rounded,
                              color: AppTheme.textPrimary,
                              size: 26,
                            ),
                            tooltip: 'Следующий трек',
                            onPressed: () {
                              HapticFeedback.selectionClick();
                              widget.audioHandler.skipToNext();
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          ),
        );
      },
    ),
  );
}
}
