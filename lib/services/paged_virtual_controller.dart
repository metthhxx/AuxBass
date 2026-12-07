import 'dart:async';
import 'dart:math';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'api_exception.dart';

class PagedSlice<T> {
  final List<T> items;
  final int total;

  const PagedSlice({required this.items, required this.total});
}

typedef VirtualPageFetcher<T> = Future<PagedSlice<T>> Function(
  int offset,
  int limit,
  CancelToken cancelToken,
);

class PagedVirtualController<T> extends ChangeNotifier {
  final VirtualPageFetcher<T> fetchPage;
  final int pageSize;
  final int maxCachedPages;
  final int maxConcurrent;
  final int overscan;
  final bool pinFirstPage;

  int _total = 0;
  bool _isInitialLoading = false;
  bool _initialized = false;
  String? _errorMessage;

  final Map<int, T> _items = <int, T>{};
  final Set<int> _loadedPages = <int>{};
  final Map<int, CancelToken> _pendingPages = <int, CancelToken>{};
  final ValueNotifier<bool> isFastScrollingNotifier = ValueNotifier<bool>(false);

  Timer? _dwellTimer;
  int _lastFirstVisible = 0;
  int _lastLastVisible = 20;
  bool _disposed = false;

  PagedVirtualController({
    required this.fetchPage,
    this.pageSize = 50,
    this.maxCachedPages = 12,
    this.maxConcurrent = 2,
    this.overscan = 10,
    this.pinFirstPage = true,
  });

  int get total => _total;
  bool get isInitialLoading => _isInitialLoading;
  bool get initialized => _initialized;
  String? get errorMessage => _errorMessage;
  int get loadedPagesCount => _loadedPages.length;
  int get cachedItemsCount => _items.length;

  @visibleForTesting
  Set<int> get loadedPages => Set.unmodifiable(_loadedPages);

  @visibleForTesting
  Set<int> get pendingOffsets => Set.unmodifiable(_pendingPages.keys);

  T? itemAt(int index) => _items[index];

  List<T> get loadedItems {
    if (_items.isEmpty) return const [];
    final keys = _items.keys.toList()..sort();
    return [for (final k in keys) _items[k] as T];
  }

  void seedInitial(List<T> items, int total) {
    _abortAllPending();
    _items.clear();
    _loadedPages.clear();
    for (int i = 0; i < items.length; i++) {
      _items[i] = items[i];
      if (i % pageSize == 0) {
        _loadedPages.add(i);
      }
    }
    _total = total;
    _initialized = true;
    _isInitialLoading = false;
    _errorMessage = null;
    if (!_disposed) notifyListeners();
  }

  Future<void> loadInitial({bool force = false}) async {
    if (_disposed) return;
    if (_initialized && !force && _loadedPages.contains(0)) return;
    _isInitialLoading = true;
    _errorMessage = null;
    if (!_disposed) notifyListeners();

    await _fetchPageOffset(0);
  }

  Future<void> reset() async {
    _abortAllPending();
    _items.clear();
    _loadedPages.clear();
    _total = 0;
    _initialized = false;
    _errorMessage = null;
    _lastFirstVisible = 0;
    _lastLastVisible = 20;
    await loadInitial(force: true);
  }

  void updateVisibleRange(
    int firstVisible,
    int lastVisible, {
    double velocityPxPerMs = 0,
  }) {
    if (_disposed || _total <= 0) return;
    _lastFirstVisible = max(0, firstVisible);
    _lastLastVisible = max(_lastFirstVisible, lastVisible);

    _cancelOutOfRangePending(_lastFirstVisible, _lastLastVisible);

    final isFast = velocityPxPerMs > 1.5;
    if (isFast && !isFastScrollingNotifier.value) {
      isFastScrollingNotifier.value = true;
    }

    final delayMs = velocityPxPerMs > 1.0 ? 100 : 30;
    _dwellTimer?.cancel();
    _dwellTimer = Timer(Duration(milliseconds: delayMs), () {
      _dwellTimer = null;
      if (isFastScrollingNotifier.value) {
        isFastScrollingNotifier.value = false;
      }
      _checkNeededPages(_lastFirstVisible, _lastLastVisible);
    });
  }

  void onScrollEnd(int firstVisible, int lastVisible) {
    if (_disposed || _total <= 0) return;
    _lastFirstVisible = max(0, firstVisible);
    _lastLastVisible = max(_lastFirstVisible, lastVisible);
    _dwellTimer?.cancel();
    _dwellTimer = null;
    if (isFastScrollingNotifier.value) {
      isFastScrollingNotifier.value = false;
    }
    _cancelOutOfRangePending(_lastFirstVisible, _lastLastVisible);
    _checkNeededPages(_lastFirstVisible, _lastLastVisible);
  }

  int _safeBuffer() => max(pageSize * 2, overscan + pageSize);

  void _cancelOutOfRangePending(int firstVisible, int lastVisible) {
    final buffer = _safeBuffer();
    final minSafe = max(0, firstVisible - overscan - buffer);
    final maxSafe = lastVisible + overscan + buffer;

    final toCancel = <int>[];
    for (final offset in _pendingPages.keys) {
      final pageEnd = offset + pageSize;
      if (pageEnd <= minSafe || offset >= maxSafe) {
        toCancel.add(offset);
      }
    }
    for (final offset in toCancel) {
      final token = _pendingPages.remove(offset);
      if (token != null && !token.isCancelled) {
        token.cancel('Scrolled out of viewport');
      }
    }
  }

  void _checkNeededPages(int firstVisible, int lastVisible) {
    if (_disposed || _total <= 0) return;
    if (_pendingPages.length >= maxConcurrent) return;

    final start = max(0, firstVisible - overscan);
    final end = min(_total, lastVisible + overscan + 1);
    final neededOffsets = <int>{};

    for (int i = start; i < end; i++) {
      if (!_items.containsKey(i)) {
        final pageOffset = (i ~/ pageSize) * pageSize;
        if (!_loadedPages.contains(pageOffset) &&
            !_pendingPages.containsKey(pageOffset)) {
          neededOffsets.add(pageOffset);
        }
      }
    }

    if (neededOffsets.isEmpty) return;

    final center = (start + end) / 2.0;
    final sorted = neededOffsets.toList()
      ..sort((a, b) {
        final distA = ((a + pageSize / 2.0) - center).abs();
        final distB = ((b + pageSize / 2.0) - center).abs();
        return distA.compareTo(distB);
      });

    for (final offset in sorted) {
      if (_pendingPages.length >= maxConcurrent) break;
      _fetchPageOffset(offset);
    }
  }

  Future<void> _fetchPageOffset(int pageOffset) async {
    if (_disposed) return;
    if (_loadedPages.contains(pageOffset) || _pendingPages.containsKey(pageOffset)) {
      return;
    }

    final cancelToken = CancelToken();
    _pendingPages[pageOffset] = cancelToken;

    try {
      final result = await fetchPage(pageOffset, pageSize, cancelToken);
      if (_disposed || cancelToken.isCancelled) return;

      _total = result.total;
      for (int i = 0; i < result.items.length; i++) {
        _items[pageOffset + i] = result.items[i];
      }
      _loadedPages.add(pageOffset);
      _errorMessage = null;
      _evictDistantPages(_lastFirstVisible, _lastLastVisible);
    } on DioException catch (de) {
      if (de.type != DioExceptionType.cancel && !_disposed && !_initialized) {
        _errorMessage = apiErrorMessage(de);
      }
    } catch (e) {
      if (!_disposed && !_initialized) {
        _errorMessage = apiErrorMessage(e);
      }
    } finally {
      _pendingPages.remove(pageOffset);
      _isInitialLoading = false;
      _initialized = true;
      if (!_disposed) {
        notifyListeners();
        _checkNeededPages(_lastFirstVisible, _lastLastVisible);
      }
    }
  }

  void _evictDistantPages(int firstVisible, int lastVisible) {
    if (_loadedPages.length <= maxCachedPages) return;

    final start = max(0, firstVisible - overscan);
    final end = lastVisible + overscan;
    final buffer = _safeBuffer();
    final minSafe = max(0, start - buffer);
    final maxSafe = end + buffer;
    final center = (start + end) / 2.0;

    final candidates = <_EvictionCandidate>[];
    for (final offset in _loadedPages) {
      if (pinFirstPage && offset == 0) continue;
      final pageEnd = offset + pageSize;
      if (pageEnd <= minSafe || offset >= maxSafe) {
        final dist = ((offset + pageSize / 2.0) - center).abs();
        candidates.add(_EvictionCandidate(offset, dist));
      }
    }

    candidates.sort((a, b) => b.distance.compareTo(a.distance));
    final toEvictCount = _loadedPages.length - maxCachedPages;
    if (toEvictCount <= 0 || candidates.isEmpty) return;

    for (final c in candidates.take(toEvictCount)) {
      for (int i = 0; i < pageSize; i++) {
        _items.remove(c.offset + i);
      }
      _loadedPages.remove(c.offset);
    }
  }

  void _abortAllPending() {
    _dwellTimer?.cancel();
    _dwellTimer = null;
    for (final token in _pendingPages.values) {
      if (!token.isCancelled) {
        token.cancel('Controller reset/disposed');
      }
    }
    _pendingPages.clear();
  }

  @override
  void dispose() {
    _disposed = true;
    _abortAllPending();
    isFastScrollingNotifier.dispose();
    _items.clear();
    _loadedPages.clear();
    super.dispose();
  }
}

class _EvictionCandidate {
  final int offset;
  final double distance;

  const _EvictionCandidate(this.offset, this.distance);
}
