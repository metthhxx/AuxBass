import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aux_player/services/connectivity_service.dart';
import 'package:aux_player/widgets/offline_banner.dart';

/// G6: вместо заглушки `expect(1 + 1, 2)` — реальные виджет-тесты
/// офлайн-баннера (G8), который зависит от состояния сети.
void main() {
  Widget wrap(Widget child) => MaterialApp(
        home: Scaffold(body: Column(children: [child])),
      );

  tearDown(() {
    // Не оставляем глобальное состояние «офлайн» для следующих тестов.
    ConnectivityService.instance.isOnline.value = true;
  });

  testWidgets('OfflineBanner скрыт, когда сеть есть', (tester) async {
    ConnectivityService.instance.isOnline.value = true;

    await tester.pumpWidget(wrap(const OfflineBanner()));
    await tester.pumpAndSettle();

    expect(find.text('Нет подключения к интернету'), findsNothing);
    expect(find.byIcon(Icons.wifi_off_rounded), findsNothing);
  });

  testWidgets('OfflineBanner показывается при потере сети', (tester) async {
    ConnectivityService.instance.isOnline.value = false;

    await tester.pumpWidget(wrap(const OfflineBanner()));
    await tester.pumpAndSettle();

    expect(find.text('Нет подключения к интернету'), findsOneWidget);
    expect(find.byIcon(Icons.wifi_off_rounded), findsOneWidget);
    expect(find.text('офлайн'), findsOneWidget);
  });

  testWidgets('OfflineBanner реагирует на восстановление сети', (tester) async {
    ConnectivityService.instance.isOnline.value = false;

    await tester.pumpWidget(wrap(const OfflineBanner()));
    await tester.pumpAndSettle();
    expect(find.text('Нет подключения к интернету'), findsOneWidget);

    ConnectivityService.instance.isOnline.value = true;
    await tester.pumpAndSettle();

    expect(find.text('Нет подключения к интернету'), findsNothing);
  });
}
