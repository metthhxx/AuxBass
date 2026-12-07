import 'package:flutter/material.dart';

class NowPlayingPageRoute<T> extends PageRoute<T> {
  final WidgetBuilder builder;
  final bool startAtZero;
  final double initialProgress;

  double _pendingDragValue;
  bool _isDragging = false;

  NowPlayingPageRoute({
    required this.builder,
    this.startAtZero = false,
    this.initialProgress = 0.001,
  }) : _pendingDragValue = initialProgress.clamp(0.001, 0.9);

  static NowPlayingPageRoute<dynamic>? maybeOf(BuildContext context) {
    final route = ModalRoute.of(context);
    return route is NowPlayingPageRoute ? route : null;
  }

  @override
  bool get opaque => false;

  @override
  bool get barrierDismissible => false;

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => null;

  @override
  bool get maintainState => true;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 360);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 280);

  @override
  TickerFuture didPush() {
    final future = super.didPush();
    if (startAtZero) {
      _isDragging = true;
      controller?.stop();
      controller?.value = _pendingDragValue;
      return future;
    }
    controller?.animateTo(
      1.0,
      duration: transitionDuration,
      curve: Curves.easeOutCubic,
    );
    return future;
  }

  @override
  bool didPop(T? result) {
    final popped = super.didPop(result);
    if (popped && controller != null && controller!.value > 0.0) {
      final scaledMs = (reverseTransitionDuration.inMilliseconds * controller!.value)
          .round()
          .clamp(120, reverseTransitionDuration.inMilliseconds);
      controller!.animateBack(
        0.0,
        duration: Duration(milliseconds: scaledMs),
        curve: Curves.easeOutCubic,
      );
    }
    return popped;
  }

  void startDrag() {
    _isDragging = true;
    controller?.stop();
  }

  void updateDrag(double deltaDy, double viewportHeight) {
    if (viewportHeight <= 0) return;
    final c = controller;
    if (c == null) {
      _pendingDragValue = (_pendingDragValue - deltaDy / viewportHeight).clamp(0.001, 1.0);
      return;
    }
    _isDragging = true;
    c.value = (c.value - deltaDy / viewportHeight).clamp(0.001, 1.0);
  }

  void endOpenDrag(double velocity) {
    _isDragging = false;
    final c = controller;
    if (c == null) return;

    final openThreshold = (initialProgress + 0.10).clamp(0.16, 0.45);
    final shouldOpen = velocity < -150 || (velocity <= 200 && c.value > openThreshold);
    if (shouldOpen) {
      final remaining = (1.0 - c.value).clamp(0.0, 1.0);
      final ms = (transitionDuration.inMilliseconds * remaining).round().clamp(140, 320);
      c.animateTo(
        1.0,
        duration: Duration(milliseconds: ms),
        curve: Curves.easeOutCubic,
      );
    } else {
      navigator?.pop();
    }
  }

  void endCloseDrag(double velocity) {
    _isDragging = false;
    final c = controller;
    if (c == null) return;

    final shouldClose = velocity > 350 || (velocity >= -200 && c.value < 0.75);
    if (shouldClose) {
      navigator?.pop();
    } else {
      final remaining = (1.0 - c.value).clamp(0.0, 1.0);
      final ms = (240 * remaining).round().clamp(120, 240);
      c.animateTo(
        1.0,
        duration: Duration(milliseconds: ms),
        curve: Curves.easeOutCubic,
      );
    }
  }

  bool get isDragging => _isDragging;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return builder(context);
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final t = animation.value.clamp(0.0, 1.0);
    final topRadius = 24.0 * (1.0 - t);
    final scrimAlpha = (0.72 * t).clamp(0.0, 0.72);

    return Stack(
      fit: StackFit.expand,
      children: [
        IgnorePointer(
          child: ColoredBox(
            color: Colors.black.withValues(alpha: scrimAlpha),
          ),
        ),
        FractionalTranslation(
          translation: Offset(0.0, 1.0 - t),
          child: ClipRRect(
            borderRadius: topRadius > 0.5
                ? BorderRadius.vertical(top: Radius.circular(topRadius))
                : BorderRadius.zero,
            child: child,
          ),
        ),
      ],
    );
  }
}

