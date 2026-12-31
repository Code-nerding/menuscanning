import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/app_exception.dart';
import '../../domain/organization.dart';
import '../../domain/restaurant.dart';
import '../../state/workspace.dart';
import '../../widgets/async_view.dart';
import 'insights_page.dart';
import 'menu_editor_page.dart';
import 'order_board_page.dart';
import 'reviews_page.dart';
import 'settings_page.dart';
import 'tables_page.dart';

typedef _PageBuilder = Widget Function(Organization, Restaurant);

enum _Section {
  orders('Orders', Icons.receipt_long_outlined, _orders),
  menu('Menu', Icons.restaurant_menu_rounded, _menu),
  tables('Tables', Icons.qr_code_2_rounded, _tables),
  reviews('Reviews', Icons.star_outline_rounded, _reviews),
  insights('Insights', Icons.bar_chart_rounded, _insights, managersOnly: true),
  settings('Settings', Icons.tune_rounded, _settings, managersOnly: true);

  const _Section(this.label, this.icon, this.page, {this.managersOnly = false});

  final String label;
  final IconData icon;
  final _PageBuilder page;
  final bool managersOnly;
}

Widget _orders(Organization o, Restaurant r) =>
    OrderBoardPage(organization: o, restaurant: r);
Widget _menu(Organization o, Restaurant r) =>
    MenuEditorPage(organization: o, restaurant: r);
Widget _tables(Organization o, Restaurant r) =>
    TablesPage(organization: o, restaurant: r);
Widget _reviews(Organization o, Restaurant r) =>
    ReviewsPage(organization: o, restaurant: r);
Widget _insights(Organization o, Restaurant r) =>
    InsightsPage(organization: o, restaurant: r);
Widget _settings(Organization o, Restaurant r) =>
    SettingsPage(key: ValueKey(r.id), restaurant: r);

/// Navigation around one restaurant's pages: a rail on wide screens, a bar at
/// the bottom on phones.
class RestaurantShell extends StatelessWidget {
  const RestaurantShell({
    super.key,
    required this.restaurantId,
    required this.section,
  });

  final String restaurantId;
  final String section;

  @override
  Widget build(BuildContext context) {
    final workspace = context.watch<Workspace>();
    final found = workspace.find(restaurantId);
    if (found == null) {
      // Opened directly by link: load the workspace, then look again.
      return Scaffold(
        appBar: AppBar(),
        body: AsyncView(
          load: () async {
            await workspace.load();
            if (workspace.find(restaurantId) == null) {
              throw AppException.notFound;
            }
          },
          builder: (_, _, _) => const SizedBox.shrink(),
        ),
      );
    }

    final (:organization, :restaurant) = found;
    final sections = [
      for (final section in _Section.values)
        if (!section.managersOnly || organization.canManage) section,
    ];
    final current = sections.firstWhere(
      (s) => s.name == section,
      orElse: () => _Section.orders,
    );
    final index = sections.indexOf(current);
    void open(int index) =>
        context.go('/console/$restaurantId/${sections[index].name}');
    final page = KeyedSubtree(
      key: ValueKey((restaurantId, current)),
      child: current.page(organization, restaurant),
    );
    final isWide = MediaQuery.sizeOf(context).width >= 840;

    return Scaffold(
      appBar: AppBar(
        title: Text(restaurant.name),
        leading: IconButton(
          tooltip: 'All restaurants',
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => context.go('/console'),
        ),
        actions: [
          IconButton(
            tooltip: 'See the public menu',
            icon: const Icon(Icons.visibility_outlined),
            onPressed: () => context.push('/r/${restaurant.slug}'),
          ),
        ],
      ),
      body: isWide
          ? Row(
              children: [
                NavigationRail(
                  labelType: NavigationRailLabelType.all,
                  selectedIndex: index,
                  onDestinationSelected: open,
                  destinations: [
                    for (final section in sections)
                      NavigationRailDestination(
                        icon: Icon(section.icon),
                        label: Text(section.label),
                      ),
                  ],
                ),
                const VerticalDivider(width: 1),
                Expanded(child: page),
              ],
            )
          : page,
      bottomNavigationBar: isWide
          ? null
          : NavigationBar(
              labelBehavior:
                  NavigationDestinationLabelBehavior.onlyShowSelected,
              selectedIndex: index,
              onDestinationSelected: open,
              destinations: [
                for (final section in sections)
                  NavigationDestination(
                    icon: Icon(section.icon),
                    label: section.label,
                  ),
              ],
            ),
    );
  }
}
