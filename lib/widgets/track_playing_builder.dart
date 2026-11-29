import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import '../models/track.dart';

/// Перестраивает только ту часть строки, которая зависит от того,
/// играет ли именно этот трек.
///
/// Раньше каждая строка списка подписывалась на `currentTrackNotifier`
/// целиком: при смене трека перестраивались ВСЕ N строк (E7), даже те,
/// чей флаг «играет» не изменился. Здесь строка слушает производный
/// `ValueNotifier<bool>`, который меняется только когда флаг реально
/// переключился, — при переходе между треками перестраиваются ровно
/// две строки (старая и новая).
class TrackPlayingBuilder extends StatefulWidget {
  final ValueListenable<Track?> currentTrack;
  final int trackId;
  final Widget Function(BuildContext context, bool isPlaying) builder;

  const TrackPlayingBuilder({
    super.key,
    required this.currentTrack,
    required this.trackId,
    required this.builder,
  });

  @override
  State<TrackPlayingBuilder> createState() => _TrackPlayingBuilderState();
}

class _TrackPlayingBuilderState extends State<TrackPlayingBuilder> {
  late final ValueNotifier<bool> _isPlaying;

  @override
  void initState() {
    super.initState();
    _isPlaying = ValueNotifier<bool>(_compute());
    widget.currentTrack.addListener(_onChanged);
  }

  bool _compute() => widget.currentTrack.value?.id == widget.trackId;

  void _onChanged() {
    final next = _compute();
    if (_isPlaying.value != next) _isPlaying.value = next;
  }

  @override
  void didUpdateWidget(covariant TrackPlayingBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentTrack != widget.currentTrack) {
      oldWidget.currentTrack.removeListener(_onChanged);
      widget.currentTrack.addListener(_onChanged);
    }
    if (oldWidget.trackId != widget.trackId) {
      _onChanged();
    }
  }

  @override
  void dispose() {
    widget.currentTrack.removeListener(_onChanged);
    _isPlaying.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: _isPlaying,
      builder: (context, isPlaying, _) => widget.builder(context, isPlaying),
    );
  }
}
