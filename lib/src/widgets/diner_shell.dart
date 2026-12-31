import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/l10n.dart';

/// Bottom navigation for diners.
class DinerShell extends StatelessWidget {
  const DinerShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: shell,
    bottomNavigationBar: NavigationBar(
      selectedIndex: shell.currentIndex,
      onDestinationSelected: (index) =>
          shell.goBranch(index, initialLocation: index == shell.currentIndex),
      destinations: [
        NavigationDestination(
          icon: const Icon(Icons.qr_code_rounded),
          label: context.l10n.home,
        ),
        NavigationDestination(
          icon: const Icon(Icons.receipt_long_outlined),
          label: context.l10n.orders,
        ),
        NavigationDestination(
          icon: const Icon(Icons.person_outline_rounded),
          label: context.l10n.account,
        ),
      ],
    ),
  );
}
