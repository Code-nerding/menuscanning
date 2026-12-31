import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:menuscan/src/core/money.dart';
import 'package:menuscan/src/core/table_code.dart';
import 'package:menuscan/src/core/theme.dart';
import 'package:menuscan/src/data/demo/demo_store.dart';
import 'package:menuscan/src/data/menu_cache.dart';
import 'package:menuscan/src/domain/cart.dart';
import 'package:menuscan/src/domain/enums.dart';
import 'package:menuscan/src/domain/menu.dart';
import 'package:menuscan/src/domain/restaurant.dart';
import 'package:menuscan/src/router.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _token = '11111111-1111-4111-8111-111111111111';

Restaurant _restaurant({int tax = 1800, bool included = true}) => Restaurant(
  id: 'r',
  organizationId: 'o',
  name: 'R',
  slug: 'r',
  taxRateBp: tax,
  pricesIncludeTax: included,
);

const _dish = Dish(
  id: 'd',
  restaurantId: 'r',
  categoryId: 'c',
  name: 'Dish',
  priceMinor: 1000,
  optionGroups: [
    OptionGroup(
      id: 'size',
      name: 'Size',
      min: 1,
      max: 1,
      options: [
        DishOption(id: 's', name: 'Small'),
        DishOption(id: 'l', name: 'Large', priceMinor: 250),
      ],
    ),
    OptionGroup(
      id: 'extra',
      name: 'Extras',
      min: 0,
      max: 2,
      options: [DishOption(id: 'egg', name: 'Egg', priceMinor: 100)],
    ),
  ],
);

void main() {
  group('Money', () {
    test('respects each currency’s decimals', () {
      expect(Money.format(1250, 'USD', locale: 'en'), r'$12.50');
      expect(Money.format(6500, 'RWF', locale: 'en'), contains('6,500'));
      expect(Money.toInput(1250, 'USD'), '12.50');
      expect(Money.toInput(6500, 'RWF'), '6500');
    });

    test('falls back for locales intl does not know', () {
      expect(Money.format(6500, 'RWF', locale: 'rw'), contains('6,500'));
    });

    test('parses input exactly', () {
      expect(Money.parse('12.5', 'USD'), 1250);
      expect(Money.parse('12,05', 'USD'), 1205);
      expect(Money.parse('0.29', 'USD'), 29);
      expect(Money.parse('6500', 'RWF'), 6500);
    });

    test('rejects what the currency cannot hold', () {
      for (final input in ['', 'abc', '-1', '1.234', '1e3']) {
        expect(Money.parse(input, 'USD'), isNull, reason: input);
      }
      expect(Money.parse('65.5', 'RWF'), isNull);
    });
  });

  group('TableCode', () {
    test('round-trips through the printed link', () {
      final link = TableCode.link('https://menu.example/', _token);
      expect(link, 'https://menu.example/t/$_token');
      expect(TableCode.parse(link), _token);
      expect(TableCode.parse(' $_token '), _token);
    });

    test('ignores other codes', () {
      for (final code in [
        '',
        'https://example.com',
        'https://example.com/t/',
        'https://example.com/t/123',
        'WIFI:S:guest;;',
      ]) {
        expect(TableCode.parse(code), isNull, reason: code);
      }
    });
  });

  group('CartTotals', () {
    // The same cart and expected figures as supabase/tests/orders_test.sql.
    const line = CartLine(dish: _dish, optionIds: {'l', 'egg'}, quantity: 2);

    test('extracts included tax and leaves the tip untaxed', () {
      final totals = CartTotals.of([line], _restaurant(), tip: 300);
      expect(totals.subtotal, 2700);
      expect(totals.tax, 412);
      expect(totals.total, 3000);
    });

    test('adds tax on top when prices exclude it', () {
      final totals = CartTotals.of([line], _restaurant(included: false));
      expect(totals.tax, 486);
      expect(totals.total, 3186);
    });

    test('points never take the total below zero', () {
      final totals = CartTotals.of([line], _restaurant(), redeemPoints: 999999);
      expect(totals.discount, 2700);
      expect(totals.total, 0);
    });
  });

  test('CartLine enforces required and maximum choices', () {
    CartLine line(Set<String> ids) =>
        CartLine(dish: _dish, optionIds: ids, quantity: 1);
    expect(line({}).isValid, isFalse);
    expect(line({'s'}).isValid, isTrue);
    expect(line({'s', 'l'}).isValid, isFalse);
    expect(line({'l', 'egg'}).unitPriceMinor, 1350);
  });

  group('Menu', () {
    final store = DemoStore();
    final menu = Menu(
      restaurant: store.restaurant('umuseke'),
      categories: store.menuOf('umuseke'),
    );
    List<String> names(List<MenuCategory> categories) => [
      for (final category in categories)
        for (final dish in category.dishes) dish.id,
    ];

    test('combines diet, allergen and text filters', () {
      expect(
        names(menu.filtered(diets: {Diet.vegan}, without: {Allergen.nuts})),
        ['avocado', 'treetomato', 'ginger'],
      );
      expect(names(menu.filtered(query: 'LIME')), ['brochettes', 'avocado']);
      expect(menu.filtered(query: 'pizza'), isEmpty);
    });

    test('searches and shows translations, falling back to the original', () {
      expect(names(menu.filtered(query: 'chèvre', language: 'fr')), [
        'brochettes',
      ]);
      final isombe = store.dishes['isombe']!;
      expect(isombe.nameIn('fr'), 'Isombe');
    });

    test('survives a trip through the offline cache', () async {
      SharedPreferences.setMockInitialValues({});
      final cache = MenuCache(await SharedPreferences.getInstance());
      await cache.save(menu);
      final restored = cache.read('umuseke-kitchen')!;
      expect(restored.isOffline, isTrue);
      // Tags come back in enum order, so compare against a normalized menu.
      final normalized = Menu.fromJson(menu.toJson());
      expect(jsonEncode(restored.toJson()), jsonEncode(normalized.toJson()));
      expect(cache.recent().single.name, 'Umuseke Kitchen');
      expect(cache.read('unknown'), isNull);
    });
  });

  test('order steps match the database rules', () {
    expect(OrderStatus.pending.canBecome(OrderStatus.confirmed), isTrue);
    expect(OrderStatus.pending.canBecome(OrderStatus.served), isFalse);
    expect(OrderStatus.ready.canBecome(OrderStatus.cancelled), isTrue);
    expect(OrderStatus.served.canBecome(OrderStatus.cancelled), isFalse);
    expect(OrderStatus.served.canBecome(OrderStatus.refunded), isTrue);
    expect(OrderStatus.refunded.canBecome(OrderStatus.pending), isFalse);
  });

  test('enum names map to the database spelling', () {
    expect(NotificationType.orderUpdate.wire, 'order_update');
    expect(
      enumByWire(NotificationType.values, 'loyalty_reward'),
      NotificationType.loyaltyReward,
    );
  });

  test('slugs are URL-safe', () {
    expect(
      Restaurant.slugify('  Umuseke Kitchen & Bar! '),
      'umuseke-kitchen-bar',
    );
  });

  test('sign-in only returns to pages inside the app', () {
    expect(safeNext('/console'), '/console');
    expect(safeNext('//evil.example'), '/account');
    expect(safeNext('https://evil.example'), '/account');
    expect(safeNext(null), '/account');
  });

  testWidgets('chip labels stand out from the chip', (tester) async {
    for (final selected in [true, false]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(),
          home: Material(
            child: ChoiceChip(
              label: const Text('Open'),
              selected: selected,
              onSelected: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final label = tester.renderObject<RenderParagraph>(find.text('Open'));
      expect(label.text.style!.color, selected ? Colors.white : Palette.leaf);
    }
  });

  test('text stays readable on any brand colour', () {
    for (final hex in ['#FE6D00', '#FFFFFF', '#000000', '#1F7A6B', '#FFD400']) {
      final background = colorFromHex(hex);
      final a = background.computeLuminance() + 0.05;
      final b = textOn(background).computeLuminance() + 0.05;
      expect(a > b ? a / b : b / a, greaterThanOrEqualTo(4.5), reason: hex);
    }
    expect(colorFromHex('nonsense'), Palette.orange);
    expect(colorFromHex('#1F7A6B'), const Color(0xFF1F7A6B));
  });
}
