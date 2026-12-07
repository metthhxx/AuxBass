import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aux_player/models/track.dart';
import 'package:aux_player/widgets/share_sheet.dart';
import 'package:aux_player/widgets/track_tile.dart';

void main() {
  testWidgets('TrackTile не отображает кнопку лайка в строке списка', (tester) async {
    final track = Track(
      id: 42,
      title: 'Very Long Track Name That Needs Space',
      artist: 'Reso',
      duration: 215,
      isLiked: true,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TrackTile(
            track: track,
            isPlaying: false,
            onTap: () {},
          ),
        ),
      ),
    );

    expect(find.text('Very Long Track Name That Needs Space'), findsOneWidget);
    expect(find.byIcon(Icons.favorite_rounded), findsNothing);
    expect(find.byIcon(Icons.favorite_border_rounded), findsNothing);
  });

  testWidgets('ShareSheet показывает превью и все способы поделиться треком', (tester) async {
    const payload = SharePayload(
      type: ShareEntityType.track,
      id: '42',
      title: 'War Machine',
      subtitle: 'Reso',
      webUrl: 'https://aux.ganj4craft.ru/track/42',
      copyText: 'Reso — War Machine',
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ShareSheet(payload: payload),
          ),
        ),
      ),
    );

    expect(find.text('War Machine'), findsOneWidget);
    expect(find.text('Отправить в чат Telegram'), findsOneWidget);
    expect(find.text('Отправить себе в Telegram'), findsOneWidget);
    expect(find.text('Поделиться через приложение…'), findsOneWidget);
    expect(find.text('Скопировать ссылку'), findsOneWidget);
    expect(find.text('Скопировать «Reso — War Machine»'), findsOneWidget);
    expect(find.text('@auxbassbot track:42'), findsOneWidget);
  });
}
