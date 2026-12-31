import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/menu.dart';
import '../domain/restaurant.dart';

/// Keeps the most recently opened menus on the device for offline use.
class MenuCache {
  MenuCache(this._preferences);

  static const _indexKey = 'menu_cache.index';
  static const _capacity = 10;

  final SharedPreferences _preferences;

  static String _key(String slug) => 'menu_cache.$slug';

  Future<void> save(Menu menu) async {
    final slug = menu.restaurant.slug;
    final index = [
      slug,
      ...?_preferences.getStringList(_indexKey)?.where((s) => s != slug),
    ];
    for (final evicted in index.skip(_capacity)) {
      await _preferences.remove(_key(evicted));
    }
    await _preferences.setString(_key(slug), jsonEncode(menu.toJson()));
    await _preferences.setStringList(_indexKey, index.take(_capacity).toList());
  }

  Menu? read(String slug) {
    final stored = _preferences.getString(_key(slug));
    if (stored == null) return null;
    try {
      return Menu.fromJson(jsonDecode(stored) as Json, isOffline: true);
    } catch (_) {
      return null; // Written by an incompatible version of the app.
    }
  }

  /// Restaurants opened on this device, most recent first.
  List<Restaurant> recent() => [
    for (final slug in _preferences.getStringList(_indexKey) ?? const [])
      if (read(slug) case final menu?) menu.restaurant,
  ];
}
