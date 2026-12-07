import 'dart:collection';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

class ScrollImageScope extends InheritedNotifier<ValueListenable<bool>> {
  const ScrollImageScope({
    super.key,
    required ValueListenable<bool> isFastScrolling,
    required super.child,
  }) : super(notifier: isFastScrolling);

  static bool isFastScrolling(BuildContext context) {
    final scope =
        context.dependOnInheritedWidgetOfExactType<ScrollImageScope>();
    return scope?.notifier?.value ?? false;
  }
}

class ScrollAwareImage extends StatefulWidget {
  static final LinkedHashSet<String> _loadedUrls = LinkedHashSet<String>();
  static const int _maxTrackedUrls = 600;

  final String imageUrl;
  final int? memCacheWidth;
  final int? memCacheHeight;
  final int? maxWidthDiskCache;
  final int? maxHeightDiskCache;
  final BoxFit fit;
  final Widget placeholder;
  final Widget errorWidget;

  const ScrollAwareImage({
    super.key,
    required this.imageUrl,
    this.memCacheWidth,
    this.memCacheHeight,
    this.maxWidthDiskCache,
    this.maxHeightDiskCache,
    this.fit = BoxFit.cover,
    required this.placeholder,
    required this.errorWidget,
  });

  static void markLoaded(String url) {
    if (_loadedUrls.contains(url)) return;
    if (_loadedUrls.length >= _maxTrackedUrls) {
      _loadedUrls.remove(_loadedUrls.first);
    }
    _loadedUrls.add(url);
  }

  @override
  State<ScrollAwareImage> createState() => _ScrollAwareImageState();
}

class _ScrollAwareImageState extends State<ScrollAwareImage> {
  ValueNotifier<bool>? _scrollingNotifier;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextNotifier = Scrollable.maybeOf(context)?.position.isScrollingNotifier;
    if (_scrollingNotifier != nextNotifier) {
      _scrollingNotifier?.removeListener(_onScrollingChanged);
      _scrollingNotifier = nextNotifier;
      _scrollingNotifier?.addListener(_onScrollingChanged);
    }
  }

  @override
  void dispose() {
    _scrollingNotifier?.removeListener(_onScrollingChanged);
    super.dispose();
  }

  void _onScrollingChanged() {
    if (_scrollingNotifier?.value == false && mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final alreadyLoaded = ScrollAwareImage._loadedUrls.contains(widget.imageUrl);
    if (!alreadyLoaded) {
      final deferByScope = ScrollImageScope.isFastScrolling(context);
      final deferByFling = Scrollable.recommendDeferredLoadingForContext(context);
      if (deferByScope || deferByFling) {
        return widget.placeholder;
      }
    }

    return CachedNetworkImage(
      imageUrl: widget.imageUrl,
      memCacheWidth: widget.memCacheWidth,
      memCacheHeight: widget.memCacheHeight,
      maxWidthDiskCache: widget.maxWidthDiskCache,
      maxHeightDiskCache: widget.maxHeightDiskCache,
      fit: widget.fit,
      imageBuilder: (context, imageProvider) {
        ScrollAwareImage.markLoaded(widget.imageUrl);
        return Image(image: imageProvider, fit: widget.fit);
      },
      placeholder: (_, __) => widget.placeholder,
      errorWidget: (_, __, ___) => widget.errorWidget,
    );
  }
}
