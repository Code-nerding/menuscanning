import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../domain/account.dart';
import '../../domain/enums.dart';
import '../../domain/menu.dart';
import '../../domain/repositories.dart';
import '../../domain/restaurant.dart';
import '../../services/pdf_service.dart';
import '../../state/cart.dart';
import '../../widgets/async_view.dart';
import '../../widgets/common.dart';
import 'dish_sheet.dart';

class MenuPage extends StatelessWidget {
  const MenuPage({super.key, required this.slug});

  final String slug;

  @override
  Widget build(BuildContext context) {
    final diner = context.read<DinerRepository>();
    return AsyncView(
      key: ValueKey(slug),
      load: () async {
        final menu = await diner.menu(slug);
        // Preferences are a convenience; never block the menu on them.
        final profile = await diner.profile().catchError(
          (_) => const Profile(),
        );
        return (menu: menu, profile: profile);
      },
      builder: (context, data, reload) => Theme(
        data: buildTheme(brand: colorFromHex(data.menu.restaurant.brandColor)),
        child: _MenuView(
          menu: data.menu,
          profile: data.profile,
          reload: reload,
        ),
      ),
    );
  }
}

class _MenuView extends StatefulWidget {
  const _MenuView({
    required this.menu,
    required this.profile,
    required this.reload,
  });

  final Menu menu;
  final Profile profile;
  final Future<void> Function() reload;

  @override
  State<_MenuView> createState() => _MenuViewState();
}

class _MenuViewState extends State<_MenuView> {
  var _query = '';
  late Set<Diet> _diets = widget.profile.diets;
  late Set<Allergen> _without = widget.profile.avoid;

  Future<void> _openFilters() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => StatefulBuilder(
      builder: (context, setSheetState) {
        final l10n = context.l10n;
        void update(VoidCallback change) {
          setState(change);
          setSheetState(() {});
        }

        return SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SectionTitle(l10n.dietsTitle),
              ChipPicker(
                values: Diet.values,
                selected: _diets,
                label: l10n.diet,
                onChanged: (value) => update(() => _diets = value),
              ),
              SectionTitle(l10n.avoidTitle),
              ChipPicker(
                values: Allergen.values,
                selected: _without,
                label: l10n.allergen,
                onChanged: (value) => update(() => _without = value),
              ),
              const SizedBox(height: 12),
              Text(l10n.allergenNote),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: () => Navigator.pop(context),
                child: Text(l10n.showDishes),
              ),
            ],
          ),
        );
      },
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final menu = widget.menu;
    final restaurant = menu.restaurant;
    final cart = context.watch<Cart>();
    final table = cart.table?.restaurantId == restaurant.id ? cart.table : null;
    final canOrder =
        table != null && restaurant.acceptsOrders && !menu.isOffline;
    final categories = menu.filtered(
      query: _query,
      diets: _diets,
      without: _without,
      language: context.language,
    );
    final filterCount = _diets.length + _without.length;
    final onBrand = Theme.of(context).colorScheme.onPrimary;
    final text = Theme.of(context).textTheme;

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: widget.reload,
        child: CustomScrollView(
          slivers: [
            SliverAppBar(
              pinned: true,
              backgroundColor: Theme.of(context).colorScheme.primary,
              foregroundColor: onBrand,
              title: Text(
                restaurant.name,
                style: text.titleLarge!.copyWith(color: onBrand),
              ),
              actions: [
                if (table != null)
                  Center(
                    child: Text(
                      l10n.tableLabel(table.tableLabel),
                      style: text.titleMedium!.copyWith(color: onBrand),
                    ),
                  ),
                IconButton(
                  tooltip: l10n.downloadPdf,
                  icon: const Icon(Icons.download_rounded),
                  onPressed: () => attempt(
                    context,
                    () => PdfService.shareMenu(menu, l10n, context.language),
                  ),
                ),
              ],
            ),
            SliverToBoxAdapter(
              child: _Centered(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 12,
                  children: [
                    const SizedBox(height: 4),
                    if (restaurant.description.isNotEmpty)
                      Text(restaurant.description, style: text.bodyLarge),
                    if (menu.isOffline)
                      _Notice(l10n.offlineMenu)
                    else if (!restaurant.acceptsOrders)
                      _Notice(l10n.ordersPaused)
                    else if (table == null)
                      _Notice(l10n.browseOnly),
                    Row(
                      spacing: 8,
                      children: [
                        Expanded(
                          child: TextField(
                            decoration: InputDecoration(
                              hintText: l10n.searchDishes,
                              prefixIcon: const Icon(Icons.search_rounded),
                              isDense: true,
                            ),
                            onChanged: (value) =>
                                setState(() => _query = value),
                          ),
                        ),
                        Badge(
                          isLabelVisible: filterCount > 0,
                          label: Text('$filterCount'),
                          child: IconButton.outlined(
                            tooltip: l10n.filters,
                            icon: const Icon(Icons.tune_rounded),
                            onPressed: _openFilters,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (categories.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: menu.categories.every((c) => c.dishes.isEmpty)
                    ? EmptyView(message: l10n.emptyMenu)
                    : EmptyView(
                        message: l10n.noMatches,
                        action: filterCount == 0
                            ? null
                            : OutlinedButton(
                                onPressed: () => setState(() {
                                  _diets = const {};
                                  _without = const {};
                                }),
                                child: Text(l10n.clearFilters),
                              ),
                      ),
              ),
            for (final category in categories) ...[
              SliverToBoxAdapter(
                child: _Centered(
                  child: SectionTitle(category.nameIn(context.language)),
                ),
              ),
              SliverList.separated(
                itemCount: category.dishes.length,
                separatorBuilder: (_, _) => const _Centered(child: Divider()),
                itemBuilder: (context, index) => _Centered(
                  child: DishRow(
                    dish: category.dishes[index],
                    currency: restaurant.currency,
                    onTap: () => showDishSheet(
                      context,
                      dish: category.dishes[index],
                      restaurant: restaurant,
                      canOrder: canOrder,
                    ),
                  ),
                ),
              ),
            ],
            const SliverToBoxAdapter(child: SizedBox(height: 96)),
          ],
        ),
      ),
      bottomNavigationBar: table == null || cart.count == 0
          ? null
          : _CartBar(cart: cart, restaurant: restaurant),
    );
  }
}

class _CartBar extends StatelessWidget {
  const _CartBar({required this.cart, required this.restaurant});

  final Cart cart;
  final Restaurant restaurant;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: _Centered(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: FilledButton(
          onPressed: () => context.push('/cart'),
          child: Row(
            children: [
              Text('${cart.count}×'),
              const SizedBox(width: 12),
              Expanded(child: Text(context.l10n.viewOrder)),
              Text(context.money(cart.subtotalMinor, restaurant.currency)),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Centered extends StatelessWidget {
  const _Centered({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
    heightFactor: 1,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 720),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: SizedBox(width: double.infinity, child: child),
      ),
    ),
  );
}

class _Notice extends StatelessWidget {
  const _Notice(this.message);

  final String message;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Palette.mist,
    child: Padding(padding: const EdgeInsets.all(12), child: Text(message)),
  );
}

class DishRow extends StatelessWidget {
  const DishRow({
    super.key,
    required this.dish,
    required this.currency,
    required this.onTap,
  });

  final Dish dish;
  final String currency;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final description = dish.descriptionIn(context.language);
    final tags = [
      if (dish.isPopular) l10n.popular,
      for (final diet in dish.dietary) l10n.diet(diet),
    ];
    return InkWell(
      onTap: onTap,
      child: Opacity(
        opacity: dish.isAvailable ? 1 : 0.55,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 16,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [
                    Text(
                      dish.nameIn(context.language),
                      style: text.titleMedium,
                    ),
                    if (description.isNotEmpty)
                      Text(
                        description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    if (tags.isNotEmpty)
                      Text(
                        tags.join(', '),
                        style: text.bodySmall!.copyWith(color: Palette.muted),
                      ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                spacing: 8,
                children: [
                  Text(
                    dish.isAvailable
                        ? context.money(dish.priceMinor, currency)
                        : l10n.soldOut,
                    style: text.titleMedium,
                  ),
                  if (dish.imageUrl case final url?)
                    DishImage(url: url, size: 72),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
