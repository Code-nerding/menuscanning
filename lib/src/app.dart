import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/l10n.dart';
import 'core/theme.dart';
import 'data/menu_cache.dart';
import 'domain/repositories.dart';
import 'router.dart';
import 'state/cart.dart';
import 'state/session.dart';
import 'state/workspace.dart';

/// Whether the app is running on sample data.
class DemoMode {
  const DemoMode(this.isOn);
  final bool isOn;
}

class MenuScanApp extends StatefulWidget {
  const MenuScanApp({
    super.key,
    required this.backend,
    required this.preferences,
    required this.menuCache,
    this.isDemo = false,
    this.initialLocation,
  });

  final Backend backend;
  final SharedPreferences preferences;
  final MenuCache menuCache;
  final bool isDemo;
  final String? initialLocation;

  @override
  State<MenuScanApp> createState() => _MenuScanAppState();
}

class _MenuScanAppState extends State<MenuScanApp> {
  late final Session _session = Session(
    widget.backend.auth,
    widget.preferences,
  );
  late final GoRouter _router = buildRouter(
    _session,
    initialLocation: widget.initialLocation,
  );

  @override
  void dispose() {
    _router.dispose();
    _session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MultiProvider(
    providers: [
      Provider<AuthRepository>.value(value: widget.backend.auth),
      Provider<DinerRepository>.value(value: widget.backend.diner),
      Provider<ConsoleRepository>.value(value: widget.backend.console),
      Provider<MenuCache>.value(value: widget.menuCache),
      Provider<DemoMode>.value(value: DemoMode(widget.isDemo)),
      ChangeNotifierProvider<Session>.value(value: _session),
      ChangeNotifierProvider(
        create: (_) => Cart(widget.backend.diner, widget.backend.auth),
      ),
      ChangeNotifierProvider(create: (_) => Workspace(widget.backend.console)),
    ],
    child: Selector<Session, Locale?>(
      selector: (_, session) => session.locale,
      builder: (context, locale, _) => MaterialApp.router(
        onGenerateTitle: (context) => context.l10n.appTitle,
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: localizationsDelegates,
        routerConfig: _router,
      ),
    ),
  );
}
