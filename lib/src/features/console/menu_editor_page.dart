import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../domain/menu.dart';
import '../../domain/organization.dart';
import '../../domain/repositories.dart';
import '../../domain/restaurant.dart';
import '../../state/workspace.dart';
import '../../widgets/async_view.dart';
import '../../widgets/common.dart';
import 'dish_editor_page.dart';

class MenuEditorPage extends StatelessWidget {
  const MenuEditorPage({
    super.key,
    required this.organization,
    required this.restaurant,
  });

  final Organization organization;
  final Restaurant restaurant;

  @override
  Widget build(BuildContext context) {
    final console = context.read<ConsoleRepository>();
    final canEdit = organization.canManage;
    return AsyncView<List<MenuCategory>>(
      load: () => console.menu(restaurant.id),
      builder: (context, categories, reload) {
        final dishCount = categories.fold(0, (sum, c) => sum + c.dishes.length);
        Future<void> editCategory(MenuCategory category) async {
          final edited = await showDialog<MenuCategory>(
            context: context,
            builder: (_) => _CategoryDialog(category: category),
          );
          if (edited == null || !context.mounted) return;
          if (await attempt(context, () => console.saveCategory(edited))) {
            await reload();
          }
        }

        return PageBody(
          maxWidth: 760,
          children: [
            Text(
              '$dishCount of ${organization.plan.maxDishes} dishes on the '
              '${organization.plan.name} plan',
            ),
            if (categories.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  'Start with a section such as “Starters”, then add dishes '
                  'to it.',
                ),
              ),
            for (final category in categories) ...[
              Row(
                children: [
                  Expanded(
                    child: SectionTitle(
                      category.isActive
                          ? category.name
                          : '${category.name} (hidden)',
                    ),
                  ),
                  if (canEdit) ...[
                    IconButton(
                      tooltip: 'Edit ${category.name}',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () => editCategory(category),
                    ),
                    IconButton(
                      tooltip: 'Delete ${category.name}',
                      icon: const Icon(Icons.delete_outline_rounded),
                      onPressed: () async {
                        final isSure = await confirm(
                          context,
                          question:
                              'Delete “${category.name}” and its '
                              '${category.dishes.length} dishes?',
                          action: 'Delete section',
                        );
                        if (!isSure || !context.mounted) return;
                        if (await attempt(
                          context,
                          () => console.deleteCategory(category.id),
                        )) {
                          await reload();
                        }
                      },
                    ),
                  ],
                ],
              ),
              for (final dish in category.dishes)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(dish.name),
                  subtitle: Text(
                    context.money(dish.priceMinor, restaurant.currency),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(dish.isAvailable ? 'Available' : 'Sold out'),
                      Semantics(
                        label: '${dish.name} available',
                        child: Switch(
                          value: dish.isAvailable,
                          onChanged: (value) async {
                            await attempt(
                              context,
                              () => console.setDishAvailability(dish.id, value),
                            );
                            await reload();
                          },
                        ),
                      ),
                    ],
                  ),
                  onTap: canEdit
                      ? () => _openDish(context, dish, categories, reload)
                      : null,
                ),
              if (canEdit)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    onPressed: () => _openDish(
                      context,
                      Dish(
                        id: '',
                        restaurantId: restaurant.id,
                        categoryId: category.id,
                        name: '',
                        priceMinor: 0,
                        sortOrder: category.dishes.length,
                      ),
                      categories,
                      reload,
                    ),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Add dish'),
                  ),
                ),
              const Divider(),
            ],
            if (canEdit) ...[
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: () => editCategory(
                  MenuCategory(
                    id: '',
                    restaurantId: restaurant.id,
                    name: '',
                    sortOrder: categories.length,
                  ),
                ),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add section'),
              ),
            ] else
              const Text(
                'You can mark dishes sold out. Managers edit the menu.',
                style: TextStyle(color: Palette.muted),
              ),
          ],
        );
      },
    );
  }

  Future<void> _openDish(
    BuildContext context,
    Dish dish,
    List<MenuCategory> categories,
    Future<void> Function() reload,
  ) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => DishEditorPage(
          dish: dish,
          categories: categories,
          currency: restaurant.currency,
        ),
      ),
    );
    if (changed ?? false) await reload();
  }
}

class _CategoryDialog extends StatefulWidget {
  const _CategoryDialog({required this.category});

  final MenuCategory category;

  @override
  State<_CategoryDialog> createState() => _CategoryDialogState();
}

class _CategoryDialogState extends State<_CategoryDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.category.name);
  late final _order = TextEditingController(
    text: '${widget.category.sortOrder + 1}',
  );
  late final _translations = {
    for (final language in languageNames.keys.skip(1))
      language: TextEditingController(
        text: widget.category.translations[language]?['name'],
      ),
  };
  late bool _isActive = widget.category.isActive;

  @override
  void dispose() {
    _name.dispose();
    _order.dispose();
    for (final controller in _translations.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(
      context,
      MenuCategory(
        id: widget.category.id,
        restaurantId: widget.category.restaurantId,
        name: _name.text.trim(),
        translations: {
          for (final MapEntry(:key, :value) in _translations.entries)
            if (value.text.trim().isNotEmpty) key: {'name': value.text.trim()},
        },
        sortOrder: int.parse(_order.text) - 1,
        isActive: _isActive,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.category.id.isEmpty ? 'Add section' : 'Edit section'),
    content: Form(
      key: _form,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 12,
          children: [
            TextFormField(
              controller: _name,
              maxLength: 60,
              decoration: const InputDecoration(labelText: 'Name'),
              validator: (value) => requiredText(context, value),
            ),
            for (final MapEntry(:key, :value) in _translations.entries)
              TextFormField(
                controller: value,
                maxLength: 60,
                decoration: InputDecoration(
                  labelText: 'Name in ${languageNames[key]} (optional)',
                ),
              ),
            TextFormField(
              controller: _order,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Position on the menu',
              ),
              validator: (value) => switch (int.tryParse(value ?? '')) {
                final position? when position >= 1 && position <= 1000 => null,
                _ => 'Enter a number from 1',
              },
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Visible to diners'),
              value: _isActive,
              onChanged: (value) => setState(() => _isActive = value),
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.l10n.cancel),
      ),
      FilledButton(onPressed: _save, child: Text(context.l10n.save)),
    ],
  );
}
