import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:menuscan/src/core/l10n.dart';
import 'package:menuscan/src/data/demo/demo_store.dart';
import 'package:menuscan/src/domain/enums.dart';
import 'package:menuscan/src/domain/menu.dart';
import 'package:menuscan/src/services/pdf_service.dart';

import 'support.dart';

const _tableLink = '/t/${DemoStore.tableToken}';

void main() {
  testWidgets('a diner scans, orders with options and points, then reviews', (
    tester,
  ) async {
    final store = DemoStore();
    final backend = await pumpApp(tester, location: _tableLink, store: store);
    expect(find.text('Table 1'), findsOneWidget);

    await tapVisible(tester, find.text('Goat brochettes'));
    await tapVisible(tester, find.text('Green salad'));
    await tapVisible(tester, find.byTooltip('+1'));
    await tapVisible(tester, find.textContaining('Add for'));
    await tapVisible(tester, find.text('View order'));

    // 2 x (6500 + 500), less the 850 points on file.
    await tapVisible(tester, find.byType(Switch));
    await tapVisible(tester, find.text('Mobile money'));
    await tapVisible(tester, find.text('Place order'));

    final order = (await backend.diner.myOrders()).single;
    expect(order.totalMinor, 14000 - 850);
    expect(order.paymentMethod, PaymentMethod.momo);
    expect(order.items.single.options, ['Green salad']);
    expect(find.text('Sent to the restaurant'), findsOneWidget);
    expect(find.text('Cancel order'), findsOneWidget);

    // The page follows the kitchen without being reloaded.
    for (final status in [
      OrderStatus.confirmed,
      OrderStatus.preparing,
      OrderStatus.ready,
      OrderStatus.served,
    ]) {
      await backend.console.setOrderStatus(order.id, status);
    }
    await tester.pumpAndSettle();
    expect(find.text('Cancel order'), findsNothing);

    await tapVisible(tester, find.text('Rate Goat brochettes'));
    await tester.tap(find.byTooltip('5 out of 5'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send review'));
    await tester.pumpAndSettle();
    expect(store.dishes['brochettes']!.ratingCount, 3);
  });

  testWidgets('points are earned only once the order is served and paid', (
    tester,
  ) async {
    final store = DemoStore();
    final backend = await pumpApp(tester, location: '/', store: store);
    final order = store.orders.values.lastWhere(
      (o) => o.status == OrderStatus.preparing,
    );
    final before = store.points['umuseke']!;
    await backend.console.setOrderStatus(order.id, OrderStatus.ready);
    await backend.console.setOrderStatus(order.id, OrderStatus.served);
    expect(store.points['umuseke'], before);
    await backend.console.recordPayment(order.id, PaymentMethod.cash);
    expect(store.points['umuseke'], before + order.subtotalMinor * 5 ~/ 100);
    await backend.console.setOrderStatus(order.id, OrderStatus.refunded);
    expect(store.points['umuseke'], before);
  });

  testWidgets('without a table the menu can be read but not ordered from', (
    tester,
  ) async {
    await pumpApp(tester, location: '/r/umuseke-kitchen');
    expect(find.textContaining('Scan the code on your table'), findsOneWidget);
    await tapVisible(tester, find.text('Goat brochettes'));
    expect(find.textContaining('Add for'), findsNothing);
  });

  testWidgets('sold-out dishes cannot be added', (tester) async {
    await pumpApp(tester, location: _tableLink);
    await tapVisible(tester, find.text('Ginger and lemon tea'));
    expect(find.textContaining('Add for'), findsNothing);
  });

  testWidgets('filters narrow the menu and can be cleared', (tester) async {
    await pumpApp(tester, location: _tableLink);
    await tester.enterText(find.byType(TextField), 'pizza');
    await tester.pumpAndSettle();
    expect(find.textContaining('No dishes match'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '');
    await tester.tap(find.byTooltip('Filters'));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.widgetWithText(FilterChip, 'Vegan'));
    await tapVisible(tester, find.text('Show dishes'));
    expect(find.text('Goat brochettes'), findsNothing);
    expect(find.text('Isombe'), findsOneWidget);
  });

  testWidgets('a dead table code explains what to do', (tester) async {
    await pumpApp(tester, location: '/t/99999999-9999-4999-8999-999999999999');
    expect(find.textContaining('Ask staff for a new one'), findsOneWidget);
  });

  testWidgets('switching language translates the interface and the menu', (
    tester,
  ) async {
    await pumpApp(tester, location: '/account');
    await tapVisible(tester, find.text('Ikinyarwanda'));
    expect(find.text('Konti'), findsWidgets);
    await tapVisible(tester, find.text('Français'));
    expect(find.text('Compte'), findsWidgets);
  });

  testWidgets('every page fits a small phone with large text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final location in ['/', _tableLink, '/orders', '/account']) {
      await pumpApp(tester, location: location, size: const Size(320, 640));
      expect(tester.takeException(), isNull, reason: location);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('order progress fits a small phone with large text', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final store = DemoStore();
    for (final id in store.orders.keys.toList()) {
      await pumpApp(
        tester,
        location: '/orders/$id',
        store: store,
        size: const Size(320, 640),
      );
      expect(tester.takeException(), isNull, reason: id);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('menu and table codes render as PDF', (tester) async {
    final store = DemoStore();
    final restaurant = store.restaurant('umuseke');
    final menu = Menu(
      restaurant: restaurant,
      categories: store.menuOf('umuseke'),
    );
    final tables = [for (final entry in store.tables.values) entry.table];
    await tester.runAsync(() async {
      final l10n = await AppLocalizations.delegate.load(const Locale('fr'));
      for (final bytes in [
        await PdfService.buildMenu(menu, l10n, 'fr'),
        await PdfService.buildTables(restaurant, [
          ...tables,
          ...tables,
        ], 'https://menu.example'),
      ]) {
        expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
      }
    });
  });
}
