import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aux_player/widgets/now_playing_route.dart';

void main() {
  testWidgets('NowPlayingPageRoute открывается и закрывается по свайпу вниз', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () {
                  Navigator.of(context).push(
                    NowPlayingPageRoute<void>(
                      builder: (ctx) => GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onVerticalDragStart: (_) => NowPlayingPageRoute.maybeOf(ctx)?.startDrag(),
                        onVerticalDragUpdate: (d) => NowPlayingPageRoute.maybeOf(ctx)
                            ?.updateDrag(d.delta.dy, MediaQuery.sizeOf(ctx).height),
                        onVerticalDragEnd: (d) => NowPlayingPageRoute.maybeOf(ctx)
                            ?.endCloseDrag(d.primaryVelocity ?? 0),
                        child: const Scaffold(
                          body: Center(child: Text('FullPlayer')),
                        ),
                      ),
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('FullPlayer'), findsOneWidget);

    await tester.drag(find.text('FullPlayer'), const Offset(0, 60));
    await tester.pumpAndSettle();
    expect(find.text('FullPlayer'), findsOneWidget);

    await tester.drag(find.text('FullPlayer'), const Offset(0, 350));
    await tester.pumpAndSettle();
    expect(find.text('FullPlayer'), findsNothing);
  });

  testWidgets('NowPlayingPageRoute поддерживает интерактивное вытягивание снизу', (tester) async {
    NowPlayingPageRoute<void>? activeRoute;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerMove: (e) {
                final h = MediaQuery.sizeOf(context).height;
                if (activeRoute == null && e.delta.dy < -4) {
                  activeRoute = NowPlayingPageRoute<void>(
                    startAtZero: true,
                    builder: (_) => const Scaffold(
                      body: Center(child: Text('DraggedPlayer')),
                    ),
                  );
                  Navigator.of(context).push(activeRoute!);
                }
                activeRoute?.updateDrag(e.delta.dy, h);
              },
              onPointerUp: (_) {
                activeRoute?.endOpenDrag(0);
                activeRoute = null;
              },
              child: const SizedBox.expand(child: Center(child: Text('MiniBar'))),
            ),
          ),
        ),
      ),
    );

    final gesture = await tester.startGesture(tester.getCenter(find.text('MiniBar')));
    await tester.pump(const Duration(milliseconds: 16));
    await gesture.moveBy(const Offset(0, -30));
    await tester.pump(const Duration(milliseconds: 16));
    await gesture.moveBy(const Offset(0, -150));
    await tester.pump(const Duration(milliseconds: 16));
    await gesture.moveBy(const Offset(0, -120));
    await tester.pump(const Duration(milliseconds: 16));
    await gesture.up();
    await tester.pumpAndSettle();

    expect(find.text('DraggedPlayer'), findsOneWidget);
  });
}
