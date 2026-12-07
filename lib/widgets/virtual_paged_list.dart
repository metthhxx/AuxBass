import 'dart:math';
import 'package:flutter/material.dart';
import '../services/paged_virtual_controller.dart';
import '../theme/app_theme.dart';
import 'scroll_aware_image.dart';

class ScrollVelocityTracker {
  double _lastPixels = 0;
  int _lastMs = 0;

  double computeVelocity(double pixels) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final dt = max(1, now - _lastMs);
    final delta = (pixels - _lastPixels).abs();
    _lastPixels = pixels;
    _lastMs = now;
    return delta / dt;
  }
}

bool handleVirtualScrollNotification<T>(
  ScrollNotification notification,
  PagedVirtualController<T> controller,
  double itemExtent, {
  int crossAxisCount = 1,
  double leadingOffset = 0,
  ScrollVelocityTracker? tracker,
}) {
  if (notification.metrics.axis != Axis.vertical) return false;
  final effectiveExtent = itemExtent > 0 ? itemExtent : 66.0;
  final pixels = max(0.0, notification.metrics.pixels - leadingOffset);
  final viewport = notification.metrics.viewportDimension;

  final firstRow = max(0, (pixels / effectiveExtent).floor());
  final lastRow = max(firstRow, ((pixels + viewport) / effectiveExtent).ceil());
  final firstIndex = firstRow * crossAxisCount;
  final lastIndex = (lastRow + 1) * crossAxisCount - 1;

  if (notification is ScrollEndNotification) {
    controller.onScrollEnd(firstIndex, lastIndex);
  } else if (notification is ScrollUpdateNotification) {
    final velocity = tracker?.computeVelocity(notification.metrics.pixels) ?? 0;
    controller.updateVisibleRange(
      firstIndex,
      lastIndex,
      velocityPxPerMs: velocity,
    );
  }
  return false;
}

class VirtualPagedListView<T> extends StatefulWidget {
  final PagedVirtualController<T> controller;
  final double itemExtent;
  final Widget Function(BuildContext context, T item, int index) itemBuilder;
  final Widget Function(BuildContext context) skeletonBuilder;
  final String emptyText;
  final int initialSkeletonCount;
  final EdgeInsetsGeometry? padding;
  final ScrollController? scrollController;
  final Key? storageKey;

  const VirtualPagedListView({
    super.key,
    required this.controller,
    required this.itemExtent,
    required this.itemBuilder,
    required this.skeletonBuilder,
    required this.emptyText,
    this.initialSkeletonCount = 10,
    this.padding,
    this.scrollController,
    this.storageKey,
  });

  @override
  State<VirtualPagedListView<T>> createState() =>
      _VirtualPagedListViewState<T>();
}

class _VirtualPagedListViewState<T> extends State<VirtualPagedListView<T>> {
  final ScrollVelocityTracker _tracker = ScrollVelocityTracker();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;

        if (ctrl.isInitialLoading && ctrl.total == 0) {
          return ListView.builder(
            padding: widget.padding,
            itemExtent: widget.itemExtent,
            itemCount: widget.initialSkeletonCount,
            itemBuilder: (context, _) => widget.skeletonBuilder(context),
          );
        }

        if (ctrl.total == 0) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Text(
                ctrl.errorMessage ?? widget.emptyText,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppTheme.textMuted),
              ),
            ),
          );
        }

        return NotificationListener<ScrollNotification>(
          onNotification: (n) => handleVirtualScrollNotification(
            n,
            ctrl,
            widget.itemExtent,
            tracker: _tracker,
          ),
          child: ScrollImageScope(
            isFastScrolling: ctrl.isFastScrollingNotifier,
            child: ListView.builder(
              key: widget.storageKey,
              controller: widget.scrollController,
              padding: widget.padding,
              itemExtent: widget.itemExtent,
              itemCount: ctrl.total,
              itemBuilder: (context, index) {
                final item = ctrl.itemAt(index);
                if (item == null) {
                  return widget.skeletonBuilder(context);
                }
                return widget.itemBuilder(context, item, index);
              },
            ),
          ),
        );
      },
    );
  }
}

class VirtualPagedGridView<T> extends StatefulWidget {
  final PagedVirtualController<T> controller;
  final int crossAxisCount;
  final double crossAxisSpacing;
  final double mainAxisSpacing;
  final double childAspectRatio;
  final Widget Function(BuildContext context, T item, int index) itemBuilder;
  final Widget Function(BuildContext context) skeletonBuilder;
  final Widget? emptyWidget;
  final int initialSkeletonCount;
  final EdgeInsetsGeometry padding;
  final ScrollController? scrollController;

  const VirtualPagedGridView({
    super.key,
    required this.controller,
    required this.itemBuilder,
    required this.skeletonBuilder,
    this.crossAxisCount = 2,
    this.crossAxisSpacing = 14,
    this.mainAxisSpacing = 14,
    this.childAspectRatio = 0.78,
    this.emptyWidget,
    this.initialSkeletonCount = 6,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    this.scrollController,
  });

  @override
  State<VirtualPagedGridView<T>> createState() =>
      _VirtualPagedGridViewState<T>();
}

class _VirtualPagedGridViewState<T> extends State<VirtualPagedGridView<T>> {
  final ScrollVelocityTracker _tracker = ScrollVelocityTracker();

  double _estimateRowExtent(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width -
        widget.padding.horizontal -
        (widget.crossAxisCount - 1) * widget.crossAxisSpacing;
    final cellWidth = max(100.0, width / widget.crossAxisCount);
    final cellHeight = cellWidth / widget.childAspectRatio;
    return cellHeight + widget.mainAxisSpacing;
  }

  @override
  Widget build(BuildContext context) {
    final rowExtent = _estimateRowExtent(context);

    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;

        if (ctrl.isInitialLoading && ctrl.total == 0) {
          return GridView.builder(
            padding: widget.padding,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: widget.crossAxisCount,
              crossAxisSpacing: widget.crossAxisSpacing,
              mainAxisSpacing: widget.mainAxisSpacing,
              childAspectRatio: widget.childAspectRatio,
            ),
            itemCount: widget.initialSkeletonCount,
            itemBuilder: (context, _) => widget.skeletonBuilder(context),
          );
        }

        if (ctrl.total == 0) {
          return widget.emptyWidget ??
              const Center(
                child: Text(
                  'Список пуст',
                  style: TextStyle(color: AppTheme.textMuted),
                ),
              );
        }

        return NotificationListener<ScrollNotification>(
          onNotification: (n) => handleVirtualScrollNotification(
            n,
            ctrl,
            rowExtent,
            crossAxisCount: widget.crossAxisCount,
            tracker: _tracker,
          ),
          child: ScrollImageScope(
            isFastScrolling: ctrl.isFastScrollingNotifier,
            child: GridView.builder(
              controller: widget.scrollController,
              padding: widget.padding,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: widget.crossAxisCount,
                crossAxisSpacing: widget.crossAxisSpacing,
                mainAxisSpacing: widget.mainAxisSpacing,
                childAspectRatio: widget.childAspectRatio,
              ),
              itemCount: ctrl.total,
              itemBuilder: (context, index) {
                final item = ctrl.itemAt(index);
                if (item == null) {
                  return widget.skeletonBuilder(context);
                }
                return widget.itemBuilder(context, item, index);
              },
            ),
          ),
        );
      },
    );
  }
}
