import 'package:flutter/material.dart';
import '../models/track.dart';
import '../services/api_exception.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

/// Диалог редактирования метаданных трека (название / исполнитель / альбом / жанр).
///
/// Возвращает обновлённый [Track] или `null`, если пользователь отменил правку.
class TrackEditDialog extends StatefulWidget {
  final Track track;

  const TrackEditDialog({super.key, required this.track});

  static Future<Track?> show(BuildContext context, {required Track track}) {
    return showDialog<Track>(
      context: context,
      builder: (_) => TrackEditDialog(track: track),
    );
  }

  @override
  State<TrackEditDialog> createState() => _TrackEditDialogState();
}

class _TrackEditDialogState extends State<TrackEditDialog> {
  final ApiService _apiService = ApiService();

  late final TextEditingController _titleController;
  late final TextEditingController _artistController;
  late final TextEditingController _albumController;
  late final TextEditingController _genreController;

  bool _isSaving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.track.title);
    _artistController = TextEditingController(text: widget.track.artist);
    _albumController = TextEditingController(text: widget.track.albumName ?? '');
    _genreController = TextEditingController();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _artistController.dispose();
    _albumController.dispose();
    _genreController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final title = _titleController.text.trim();
    final artist = _artistController.text.trim();
    if (title.isEmpty || artist.isEmpty) {
      setState(() => _error = 'Название и исполнитель не могут быть пустыми.');
      return;
    }

    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      final updated = await _apiService.updateTrack(
        widget.track.id,
        title: title != widget.track.title ? title : null,
        artist: artist != widget.track.artist ? artist : null,
        album: _albumController.text.trim() != (widget.track.albumName ?? '')
            ? _albumController.text.trim()
            : null,
        genre: _genreController.text.trim().isEmpty
            ? null
            : _genreController.text.trim(),
      );
      if (mounted) Navigator.pop(context, updated);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = apiErrorMessage(e);
          _isSaving = false;
        });
      }
    }
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    String? hint,
    TextInputType? keyboardType,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        style: const TextStyle(color: AppTheme.textPrimary, fontSize: 14),
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          labelStyle: const TextStyle(color: AppTheme.textSecondary, fontSize: 13),
          hintStyle: const TextStyle(color: AppTheme.textMuted, fontSize: 13),
          filled: true,
          fillColor: AppTheme.bg3,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppTheme.bg2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Text(
        'Редактировать трек',
        style: TextStyle(color: AppTheme.textPrimary, fontSize: 18),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _field(controller: _titleController, label: 'Название'),
            _field(controller: _artistController, label: 'Исполнитель'),
            _field(
              controller: _albumController,
              label: 'Альбом',
              hint: 'Необязательно',
            ),
            _field(
              controller: _genreController,
              label: 'Жанр',
              hint: 'Необязательно',
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  _error!,
                  style: const TextStyle(color: Colors.redAccent, fontSize: 12),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.pop(context),
          child: const Text('Отмена', style: TextStyle(color: AppTheme.textMuted)),
        ),
        FilledButton(
          onPressed: _isSaving ? null : _save,
          child: _isSaving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : const Text('Сохранить'),
        ),
      ],
    );
  }
}
