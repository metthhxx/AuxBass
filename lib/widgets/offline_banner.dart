import 'package:flutter/material.dart';

import '../services/connectivity_service.dart';
import '../theme/app_theme.dart';

/// G8: тонкий офлайн-баннер.
///
/// Показывается над контентом, когда сеть пропала, и автоматически исчезает,
/// когда связь вернулась. Раньше приложение молча показывало пустые списки,
/// и пользователь не понимал, что дело в интернете, а не в пустой медиатеке.
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: ConnectivityService.instance.isOnline,
      builder: (context, online, _) {
        return AnimatedSize(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          child: online
              ? const SizedBox(width: double.infinity)
              : Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  color: Colors.orangeAccent.withAlpha(28),
                  child: Row(
                    children: [
                      const Icon(Icons.wifi_off_rounded, size: 16, color: Colors.orangeAccent),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Нет подключения к интернету',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppTheme.textSecondary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      Text(
                        'офлайн',
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.orangeAccent.withAlpha(200),
                        ),
                      ),
                    ],
                  ),
                ),
        );
      },
    );
  }
}
