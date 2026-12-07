import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aux_player/services/paged_virtual_controller.dart';
import 'package:aux_player/widgets/skeleton_widgets.dart';
import 'package:aux_player/widgets/virtual_paged_list.dart';

void main() {
  group('PagedVirtualController', () {
    test('loadInitial устанавливает total и сохраняет первую страницу', () async {
      final controller = PagedVirtualController<int>(
        pageSize: 10,
        fetchPage: (offset, limit, _) async {
          return PagedSlice(
            items: List.generate(limit, (i) => offset + i),
            total: 100,
          );
        },
      );

      await controller.loadInitial();
      expect(controller.total, 100);
      expect(controller.itemAt(0), 0);
      expect(controller.itemAt(9), 9);
      expect(controller.itemAt(15), isNull);
      controller.dispose();
    });

    test('разреженная загрузка подтягивает целевую страницу в середине списка', () async {
      final requestedOffsets = <int>[];
      final controller = PagedVirtualController<int>(
        pageSize: 10,
        overscan: 2,
        fetchPage: (offset, limit, _) async {
          requestedOffsets.add(offset);
          return PagedSlice(
            items: List.generate(limit, (i) => offset + i),
            total: 200,
          );
        },
      );

      await controller.loadInitial();
      controller.onScrollEnd(120, 129);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(requestedOffsets, contains(120));
      expect(controller.itemAt(125), 125);
      expect(controller.itemAt(50), isNull);
      controller.dispose();
    });

    test('отменяет CancelToken при выходе запроса за пределы буфера', () async {
      final tokens = <int, CancelToken>{};
      final completers = <int, Completer<PagedSlice<int>>>{};

      final controller = PagedVirtualController<int>(
        pageSize: 10,
        overscan: 2,
        fetchPage: (offset, limit, token) {
          tokens[offset] = token;
          final c = Completer<PagedSlice<int>>();
          completers[offset] = c;
          return c.future;
        },
      );

      controller.seedInitial(List.generate(10, (i) => i), 500);
      controller.onScrollEnd(50, 55);
      expect(tokens[50]?.isCancelled, isFalse);

      // Улетаем далеко от offset 50 — запрос должен быть отменён
      controller.updateVisibleRange(300, 310, velocityPxPerMs: 2.0);
      expect(tokens[50]?.isCancelled, isTrue);

      controller.dispose();
    });

    test('выгружает самые дальние страницы при превышении maxCachedPages', () async {
      final controller = PagedVirtualController<int>(
        pageSize: 10,
        maxCachedPages: 3,
        overscan: 1,
        pinFirstPage: false,
        fetchPage: (offset, limit, _) async {
          return PagedSlice(
            items: List.generate(limit, (i) => offset + i),
            total: 500,
          );
        },
      );

      await controller.loadInitial();
      controller.onScrollEnd(100, 105);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      controller.onScrollEnd(200, 205);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      controller.onScrollEnd(300, 305);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(controller.loadedPagesCount, lessThanOrEqualTo(3));
      expect(controller.itemAt(0), isNull);
      expect(controller.itemAt(302), 302);
      controller.dispose();
    });

    test('reset очищает кэш и загружает заново', () async {
      int generation = 1;
      final controller = PagedVirtualController<String>(
        pageSize: 5,
        fetchPage: (offset, limit, _) async {
          return PagedSlice(
            items: List.generate(limit, (i) => 'v$generation-${offset + i}'),
            total: 20,
          );
        },
      );

      await controller.loadInitial();
      expect(controller.itemAt(0), 'v1-0');

      generation = 2;
      await controller.reset();
      expect(controller.itemAt(0), 'v2-0');
      expect(controller.loadedPagesCount, 1);
      controller.dispose();
    });
  });

  group('VirtualPagedListView и TrackSkeleton', () {
    testWidgets('показывает элементы и TrackSkeleton для незагруженных слотов', (tester) async {
      final controller = PagedVirtualController<String>(
        pageSize: 5,
        fetchPage: (offset, limit, _) async {
          return PagedSlice(
            items: List.generate(limit, (i) => 'Item ${offset + i}'),
            total: 30,
          );
        },
      );

      controller.seedInitial(['Item 0', 'Item 1'], 30);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VirtualPagedListView<String>(
              controller: controller,
              itemExtent: 66.0,
              emptyText: 'Empty',
              skeletonBuilder: (_) => const TrackSkeleton(),
              itemBuilder: (_, item, __) => SizedBox(
                height: 66.0,
                child: Text(item),
              ),
            ),
          ),
        ),
      );

      expect(find.text('Item 0'), findsOneWidget);
      expect(find.text('Item 1'), findsOneWidget);
      expect(find.byType(TrackSkeleton), findsWidgets);

      controller.dispose();
    });
  });
}
