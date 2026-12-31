import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:menuscan/src/app.dart';
import 'package:menuscan/src/data/demo/demo_repositories.dart';
import 'package:menuscan/src/data/demo/demo_store.dart';
import 'package:menuscan/src/data/menu_cache.dart';
import 'package:menuscan/src/domain/repositories.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Starts the whole app on sample data at [location].
Future<Backend> pumpApp(
  WidgetTester tester, {
  required String location,
  DemoStore? store,
  Size size = const Size(420, 900),
}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({'locale': 'en'});
  final preferences = await SharedPreferences.getInstance();
  final cache = MenuCache(preferences);
  final backend = demoBackend(store ?? DemoStore(), cache);
  await tester.pumpWidget(
    MenuScanApp(
      backend: backend,
      preferences: preferences,
      menuCache: cache,
      isDemo: true,
      initialLocation: location,
    ),
  );
  await tester.pumpAndSettle();
  return backend;
}

/// Scrolls to [finder], then taps it.
Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder,
      200,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}
