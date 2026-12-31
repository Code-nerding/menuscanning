import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'src/app.dart';
import 'src/core/config.dart';
import 'src/data/demo/demo_repositories.dart';
import 'src/data/demo/demo_store.dart';
import 'src/data/menu_cache.dart';
import 'src/data/supabase/supabase_auth_repository.dart';
import 'src/data/supabase/supabase_console_repository.dart';
import 'src/data/supabase/supabase_diner_repository.dart';
import 'src/domain/repositories.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // QR codes hold plain links such as /t/<token>, so the web app must not
  // route on the URL fragment.
  usePathUrlStrategy();
  final preferences = await SharedPreferences.getInstance();
  final cache = MenuCache(preferences);
  runApp(
    MenuScanApp(
      backend: AppConfig.isDemo
          ? demoBackend(DemoStore(), cache)
          : await _connect(cache),
      preferences: preferences,
      menuCache: cache,
      isDemo: AppConfig.isDemo,
    ),
  );
}

Future<Backend> _connect(MenuCache cache) async {
  await Supabase.initialize(
    url: AppConfig.supabaseUrl,
    publishableKey: AppConfig.supabaseKey,
  );
  final client = Supabase.instance.client;
  return (
    auth: SupabaseAuthRepository(client, redirectUrl: AppConfig.publicUrl),
    diner: SupabaseDinerRepository(client, cache),
    console: SupabaseConsoleRepository(client),
  );
}
