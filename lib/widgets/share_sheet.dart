import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/api_exception.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

enum ShareEntityType { track, album, artist, playlist, user }

class SharePayload {
  final ShareEntityType type;
  final String id;
  final String title;
  final String? subtitle;
  final String? coverUrl;
  final String webUrl;
  final String? copyText;

  const SharePayload({
    required this.type,
    required this.id,
    required this.title,
    this.subtitle,
    this.coverUrl,
    required this.webUrl,
    this.copyText,
  });

  String get typeKey {
    switch (type) {
      case ShareEntityType.track:
        return 'track';
      case ShareEntityType.album:
        return 'album';
      case ShareEntityType.artist:
        return 'artist';
      case ShareEntityType.playlist:
        return 'playlist';
      case ShareEntityType.user:
        return 'user';
    }
  }

  String get typeLabel {
    switch (type) {
      case ShareEntityType.track:
        return 'Трек';
      case ShareEntityType.album:
        return 'Альбом';
      case ShareEntityType.artist:
        return 'Артист';
      case ShareEntityType.playlist:
        return 'Плейлист';
      case ShareEntityType.user:
        return 'Профиль';
    }
  }

  IconData get fallbackIcon {
    switch (type) {
      case ShareEntityType.track:
        return Icons.music_note_rounded;
      case ShareEntityType.album:
        return Icons.album_rounded;
      case ShareEntityType.artist:
        return Icons.person_rounded;
      case ShareEntityType.playlist:
        return Icons.queue_music_rounded;
      case ShareEntityType.user:
        return Icons.account_circle_rounded;
    }
  }

  String get telegramDeepLink =>
      'https://t.me/${ShareSheet.botUsername}?startapp=${typeKey}_$id';

  String get inlineCommand => '@${ShareSheet.botUsername} $typeKey:$id';

  bool get supportsBotSend =>
      type == ShareEntityType.track ||
      type == ShareEntityType.album ||
      type == ShareEntityType.playlist;

  bool get supportsInline => type != ShareEntityType.artist;
}

class ShareSheet extends StatefulWidget {
  static const String botUsername = 'auxbassbot';
  static const MethodChannel _shareChannel =
      MethodChannel('ru.ganj4craft.aux/share');

  final SharePayload payload;

  const ShareSheet({super.key, required this.payload});

  static Future<void> show(
    BuildContext context, {
    required SharePayload payload,
  }) {
    return showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.bg1,
      isScrollControlled: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => ShareSheet(payload: payload),
    );
  }

  @override
  State<ShareSheet> createState() => _ShareSheetState();
}

class _ShareSheetState extends State<ShareSheet> {
  final ApiService _apiService = ApiService();
  bool _isSendingToTelegram = false;

  SharePayload get _p => widget.payload;

  Future<void> _shareToTelegramChat() async {
    final shareUrl = _p.supportsInline ? _p.telegramDeepLink : _p.webUrl;
    final text = _p.copyText != null
        ? 'Послушай «${_p.copyText}» в AuxBass!'
        : 'Послушай «${_p.title}» в AuxBass!';
    final tgUri = Uri.parse(
      'https://t.me/share/url?url=${Uri.encodeComponent(shareUrl)}&text=${Uri.encodeComponent(text)}',
    );
    Navigator.pop(context);
    await launchUrl(tgUri, mode: LaunchMode.externalApplication);
  }

  Future<void> _sendToBot() async {
    if (_isSendingToTelegram) return;
    if (_p.type == ShareEntityType.track) {
      final trackId = int.tryParse(_p.id);
      if (trackId == null) return;
      setState(() => _isSendingToTelegram = true);
      try {
        await _apiService.sendTrackToTelegram(trackId);
        if (!mounted) return;
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Трек отправлен вам в Telegram')),
        );
      } catch (e) {
        if (!mounted) return;
        setState(() => _isSendingToTelegram = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(apiErrorMessage(e)),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
      return;
    }

    final botUri = Uri.parse(
      'https://t.me/${ShareSheet.botUsername}?start=files_${_p.typeKey}_${_p.id}',
    );
    Navigator.pop(context);
    await launchUrl(botUri, mode: LaunchMode.externalApplication);
  }

  Future<void> _shareNative() async {
    final caption = _p.copyText ?? _p.title;
    final fullText = '$caption\n${_p.webUrl}';
    Navigator.pop(context);
    try {
      await ShareSheet._shareChannel.invokeMethod('shareText', {
        'text': fullText,
        'subject': caption,
      });
    } catch (_) {
      Clipboard.setData(ClipboardData(text: fullText));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Ссылка скопирована в буфер обмена')),
        );
      }
    }
  }

  void _copyWebLink() {
    Navigator.pop(context);
    Clipboard.setData(ClipboardData(text: _p.webUrl));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Ссылка скопирована в буфер обмена')),
    );
  }

  void _copyTitleText() {
    Navigator.pop(context);
    final text = _p.copyText ?? _p.title;
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Название скопировано')),
    );
  }

  void _copyInlineCommand() {
    Navigator.pop(context);
    Clipboard.setData(ClipboardData(text: _p.inlineCommand));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Команда «${_p.inlineCommand}» скопирована')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.bg2,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: SizedBox(
                        width: 52,
                        height: 52,
                        child: _p.coverUrl != null
                            ? CachedNetworkImage(
                                imageUrl: _p.coverUrl!,
                                fit: BoxFit.cover,
                                errorWidget: (_, __, ___) => Container(
                                  color: AppTheme.bg3,
                                  child: Icon(_p.fallbackIcon, color: AppTheme.textMuted),
                                ),
                              )
                            : Container(
                                color: AppTheme.bg3,
                                child: Icon(_p.fallbackIcon, color: AppTheme.textMuted),
                              ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppTheme.accent.withAlpha(35),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              _p.typeLabel,
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.accentLight,
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _p.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                          if (_p.subtitle != null && _p.subtitle!.isNotEmpty)
                            Text(
                              _p.subtitle!,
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
                  ],
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.send_rounded, color: AppTheme.accentLight),
              title: const Text('Отправить в чат Telegram', style: TextStyle(color: AppTheme.textPrimary)),
              subtitle: const Text('С карточкой и кнопками плеера', style: TextStyle(color: AppTheme.textMuted, fontSize: 12)),
              onTap: _shareToTelegramChat,
            ),
            if (_p.supportsBotSend)
              ListTile(
                leading: _isSendingToTelegram
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.accentLight),
                      )
                    : const Icon(Icons.cloud_download_rounded, color: AppTheme.accentLight),
                title: Text(
                  _p.type == ShareEntityType.track ? 'Отправить себе в Telegram' : 'Скачать файлы в Telegram',
                  style: const TextStyle(color: AppTheme.textPrimary),
                ),
                subtitle: const Text('Бот пришлёт аудиофайл в личный чат', style: TextStyle(color: AppTheme.textMuted, fontSize: 12)),
                onTap: _isSendingToTelegram ? null : _sendToBot,
              ),
            ListTile(
              leading: const Icon(Icons.share_rounded, color: AppTheme.accentLight),
              title: const Text('Поделиться через приложение…', style: TextStyle(color: AppTheme.textPrimary)),
              subtitle: const Text('Системное меню Android', style: TextStyle(color: AppTheme.textMuted, fontSize: 12)),
              onTap: _shareNative,
            ),
            ListTile(
              leading: const Icon(Icons.link_rounded, color: AppTheme.accentLight),
              title: const Text('Скопировать ссылку', style: TextStyle(color: AppTheme.textPrimary)),
              subtitle: Text(
                _p.webUrl,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AppTheme.textMuted, fontSize: 12),
              ),
              onTap: _copyWebLink,
            ),
            if (_p.copyText != null)
              ListTile(
                leading: const Icon(Icons.text_fields_rounded, color: AppTheme.accentLight),
                title: Text(
                  'Скопировать «${_p.copyText}»',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppTheme.textPrimary),
                ),
                onTap: _copyTitleText,
              ),
            if (_p.supportsInline)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                child: InkWell(
                  onTap: _copyInlineCommand,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: AppTheme.bg2,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppTheme.bg4),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.bolt_rounded, size: 16, color: AppTheme.accentLight),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            _p.inlineCommand,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 12,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ),
                        const Icon(Icons.copy_rounded, size: 15, color: AppTheme.textMuted),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
