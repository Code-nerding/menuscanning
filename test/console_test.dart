import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:menuscan/src/data/demo/demo_store.dart';
import 'package:menuscan/src/domain/account.dart';
import 'package:menuscan/src/domain/enums.dart';

import 'support.dart';

const _wide = Size(1200, 900);

void main() {
  testWidgets('staff take an order from new to paid', (tester) async {
    final store = DemoStore();
    await pumpApp(
      tester,
      location: '/console/umuseke/orders',
      store: store,
      size: _wide,
    );
    final id = store.orders.values
        .firstWhere((order) => order.status == OrderStatus.pending)
        .id;
    await tapVisible(tester, find.text('Accept'));
    expect(store.orders[id]!.status, OrderStatus.confirmed);
    await tapVisible(tester, find.text('Start preparing'));
    expect(store.orders[id]!.status, OrderStatus.preparing);
    await store.changedTo(id, [OrderStatus.ready, OrderStatus.served]);
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('To pay (1)'));
    await tapVisible(tester, find.text('Paid by mobile money'));
    expect(store.orders[id]!.paymentStatus, PaymentStatus.completed);
    expect(find.text('To pay (0)'), findsOneWidget);
  });

  testWidgets('a manager adds a dish with a required choice', (tester) async {
    final store = DemoStore();
    await pumpApp(
      tester,
      location: '/console/umuseke/menu',
      store: store,
      size: _wide,
    );
    await tapVisible(tester, find.text('Add dish').first);
    await tapVisible(tester, find.text('Save dish'));
    expect(find.text('Fill this in'), findsOneWidget);

    Finder field(String label) => find.widgetWithText(TextFormField, label);
    await tester.enterText(field('Name'), 'Sambaza');
    await tester.enterText(field('Price'), '3500');
    await tapVisible(tester, find.text('Add choice'));
    await tester.enterText(field('Choice, such as “Side”'), 'Sauce');
    await tester.enterText(field('Option'), 'Garlic');
    await tapVisible(tester, find.widgetWithText(FilterChip, 'Required'));
    await tapVisible(tester, find.text('Save dish'));

    final dish = store.dishes.values.firstWhere((d) => d.name == 'Sambaza');
    expect(dish.priceMinor, 3500);
    expect(dish.optionGroups.single.isRequired, isTrue);
    expect(dish.optionGroups.single.options.single.name, 'Garlic');
    expect(find.text('Sambaza'), findsOneWidget);
  });

  testWidgets('settings are validated and saved', (tester) async {
    final store = DemoStore();
    await pumpApp(
      tester,
      location: '/console/umuseke/settings',
      store: store,
      size: _wide,
    );
    Finder field(String label) => find.widgetWithText(TextFormField, label);
    await tester.enterText(field('Tax rate (%)'), '80');
    await tapVisible(tester, find.text('Save settings'));
    expect(find.text('Enter a percentage up to 50'), findsOneWidget);
    await tester.enterText(field('Tax rate (%)'), '7,5');
    await tapVisible(tester, find.text('Save settings'));
    expect(store.restaurants['umuseke']!.taxRateBp, 750);
  });

  testWidgets('the console asks visitors to sign in, then continues', (
    tester,
  ) async {
    final store = DemoStore()..user = null;
    await pumpApp(tester, location: '/console', store: store, size: _wide);
    expect(find.text('Forgot password'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, 'a@example.test');
    await tester.enterText(find.byType(TextFormField).last, 'secret-pass');
    await tapVisible(tester, find.widgetWithText(FilledButton, 'Sign in'));
    expect(find.text('Your restaurants'), findsOneWidget);
  });

  testWidgets('an anonymous diner cannot open the console', (tester) async {
    final store = DemoStore()
      ..user = const AppUser(id: 'guest', isAnonymous: true);
    await pumpApp(
      tester,
      location: '/console/umuseke/settings',
      store: store,
      size: _wide,
    );
    expect(find.text('Save settings'), findsNothing);
    expect(find.text('Forgot password'), findsOneWidget);
  });

  testWidgets('every section fits phones and desktops', (tester) async {
    for (final size in [const Size(360, 740), _wide]) {
      for (final section in [
        'orders',
        'menu',
        'tables',
        'reviews',
        'insights',
        'settings',
      ]) {
        await pumpApp(
          tester,
          location: '/console/umuseke/$section',
          size: size,
        );
        expect(tester.takeException(), isNull, reason: '$section at $size');
        expect(find.text('Umuseke Kitchen'), findsWidgets);
        await tester.pumpWidget(const SizedBox());
      }
      await pumpApp(tester, location: '/console', size: size);
      await tapVisible(tester, find.text('Team'));
      expect(find.text('Invite someone'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    }
  });
}

extension on DemoStore {
  Future<void> changedTo(String id, List<OrderStatus> steps) async {
    for (final step in steps) {
      setStatus(id, step);
    }
  }
}
