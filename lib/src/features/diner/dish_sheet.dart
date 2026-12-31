import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../domain/cart.dart';
import '../../domain/menu.dart';
import '../../domain/repositories.dart';
import '../../domain/restaurant.dart';
import '../../state/cart.dart';
import '../../widgets/async_view.dart';
import '../../widgets/common.dart';
import '../../widgets/review_tile.dart';
import 'dish_video.dart';

Future<void> showDishSheet(
  BuildContext context, {
  required Dish dish,
  required Restaurant restaurant,
  required bool canOrder,
}) {
  final theme = Theme.of(context);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => Theme(
      data: theme,
      child: _DishSheet(
        dish: dish,
        restaurant: restaurant,
        canOrder: canOrder && dish.isAvailable,
      ),
    ),
  );
}

class _DishSheet extends StatefulWidget {
  const _DishSheet({
    required this.dish,
    required this.restaurant,
    required this.canOrder,
  });

  final Dish dish;
  final Restaurant restaurant;
  final bool canOrder;

  @override
  State<_DishSheet> createState() => _DishSheetState();
}

class _DishSheetState extends State<_DishSheet> {
  final _note = TextEditingController();
  var _quantity = 1;

  /// Required single choices start on their first option.
  late Set<String> _optionIds = {
    for (final group in widget.dish.optionGroups)
      if (group.isRequired && group.isSingleChoice) group.options.first.id,
  };

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  CartLine get _line => CartLine(
    dish: widget.dish,
    optionIds: _optionIds,
    quantity: _quantity,
    note: _note.text.trim(),
  );

  void _toggle(OptionGroup group, DishOption option, bool on) => setState(() {
    final ids = {..._optionIds};
    if (on && group.isSingleChoice) {
      ids.removeAll(group.options.map((o) => o.id));
    }
    on ? ids.add(option.id) : ids.remove(option.id);
    _optionIds = ids;
  });

  void _add() {
    context.read<Cart>().add(_line, widget.restaurant);
    showMessage(context, context.l10n.addedToOrder);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final dish = widget.dish;
    final currency = widget.restaurant.currency;
    final description = dish.descriptionIn(context.language);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 8,
                children: [
                  if (dish.videoUrl case final url?)
                    DishVideo(url: url)
                  else if (dish.imageUrl case final url?)
                    AspectRatio(
                      aspectRatio: 16 / 9,
                      child: DishImage(url: url),
                    ),
                  Text(
                    dish.nameIn(context.language),
                    style: text.headlineSmall,
                  ),
                  Text(
                    context.money(dish.priceMinor, currency),
                    style: text.titleMedium,
                  ),
                  if (description.isNotEmpty)
                    Text(description, style: text.bodyLarge),
                  if (dish.dietary.isNotEmpty)
                    Text(dish.dietary.map(l10n.diet).join(', ')),
                  if (dish.allergens.isNotEmpty)
                    Text(
                      l10n.contains(
                        dish.allergens.map(l10n.allergen).join(', '),
                      ),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  if (dish.calories case final calories?)
                    Text(
                      l10n.calories(calories),
                      style: const TextStyle(color: Palette.muted),
                    ),
                  for (final group in dish.optionGroups)
                    _OptionGroupPicker(
                      group: group,
                      currency: currency,
                      selected: _optionIds,
                      onToggle: widget.canOrder ? _toggle : null,
                    ),
                  if (widget.canOrder) ...[
                    const SizedBox(height: 8),
                    TextField(
                      controller: _note,
                      maxLength: 200,
                      decoration: InputDecoration(
                        labelText: l10n.noteForKitchen,
                      ),
                    ),
                  ],
                  SectionTitle(l10n.reviews),
                  AsyncView(
                    load: () =>
                        context.read<DinerRepository>().dishReviews(dish.id),
                    builder: (context, reviews, _) => reviews.isEmpty
                        ? Text(l10n.noReviews)
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (final review in reviews)
                                ReviewTile(review: review),
                            ],
                          ),
                  ),
                ],
              ),
            ),
          ),
          if (widget.canOrder)
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Row(
                  spacing: 12,
                  children: [
                    QuantityStepper(
                      quantity: _quantity,
                      min: 1,
                      onChanged: (value) => setState(() => _quantity = value),
                    ),
                    Expanded(
                      child: FilledButton(
                        onPressed: _line.isValid ? _add : null,
                        child: Text(
                          l10n.addToOrder(
                            context.money(_line.totalMinor, currency),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            )
          else if (!dish.isAvailable)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(l10n.soldOut, style: text.titleMedium),
            ),
        ],
      ),
    );
  }
}

class _OptionGroupPicker extends StatelessWidget {
  const _OptionGroupPicker({
    required this.group,
    required this.currency,
    required this.selected,
    required this.onToggle,
  });

  final OptionGroup group;
  final String currency;
  final Set<String> selected;
  final void Function(OptionGroup, DishOption, bool)? onToggle;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final picked = group.options.where((o) => selected.contains(o.id)).length;
    final rule = switch (group) {
      OptionGroup(isSingleChoice: true) => l10n.chooseOne,
      OptionGroup(min: 0, :final max) => l10n.chooseUpTo(max),
      OptionGroup(:final min, :final max) => l10n.chooseBetween(min, max),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(group.name),
        Text(rule, style: const TextStyle(color: Palette.muted)),
        for (final option in group.options)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            controlAffinity: ListTileControlAffinity.leading,
            checkboxShape: group.isSingleChoice ? const CircleBorder() : null,
            title: Text(
              option.name,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            secondary: option.priceMinor == 0
                ? null
                : Text('+${context.money(option.priceMinor, currency)}'),
            value: selected.contains(option.id),
            onChanged:
                onToggle == null ||
                    // At the limit, only allow taking something off.
                    (!group.isSingleChoice &&
                        picked >= group.max &&
                        !selected.contains(option.id))
                ? null
                : (on) => onToggle!(group, option, on!),
          ),
      ],
    );
  }
}

class QuantityStepper extends StatelessWidget {
  const QuantityStepper({
    super.key,
    required this.quantity,
    required this.onChanged,
    this.min = 0,
  });

  final int quantity;
  final int min;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      IconButton.outlined(
        tooltip: '−1',
        onPressed: quantity > min ? () => onChanged(quantity - 1) : null,
        icon: const Icon(Icons.remove_rounded),
      ),
      SizedBox(
        width: 32,
        child: Text(
          '$quantity',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleMedium,
        ),
      ),
      IconButton.outlined(
        tooltip: '+1',
        onPressed: quantity < 50 ? () => onChanged(quantity + 1) : null,
        icon: const Icon(Icons.add_rounded),
      ),
    ],
  );
}
