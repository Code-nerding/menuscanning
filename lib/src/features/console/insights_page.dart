import 'dart:math';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../domain/organization.dart';
import '../../domain/repositories.dart';
import '../../domain/restaurant.dart';
import '../../widgets/async_view.dart';
import '../../widgets/common.dart';

class InsightsPage extends StatefulWidget {
  const InsightsPage({
    super.key,
    required this.organization,
    required this.restaurant,
  });

  final Organization organization;
  final Restaurant restaurant;

  @override
  State<InsightsPage> createState() => _InsightsPageState();
}

class _InsightsPageState extends State<InsightsPage> {
  var _days = 14;

  @override
  Widget build(BuildContext context) {
    final console = context.read<ConsoleRepository>();
    final restaurant = widget.restaurant;
    final plan = widget.organization.plan;
    if (!plan.hasAnalytics) {
      return const EmptyView(
        message:
            'Sales, best sellers and promotions are part of the Growth plan.',
      );
    }
    return PageBody(
      maxWidth: 760,
      children: [
        Wrap(
          spacing: 8,
          children: [
            for (final days in [7, 14, 30])
              ChoiceChip(
                label: Text('Last $days days'),
                selected: _days == days,
                onSelected: (_) => setState(() => _days = days),
              ),
          ],
        ),
        const SizedBox(height: 24),
        AsyncView<Analytics>(
          key: ValueKey(_days),
          load: () => console.analytics(restaurant.id, _days),
          builder: (context, analytics, _) =>
              _Report(analytics: analytics, currency: restaurant.currency),
        ),
        if (plan.hasPromotions) _PromotionForm(restaurant: restaurant),
      ],
    );
  }
}

class _Report extends StatelessWidget {
  const _Report({required this.analytics, required this.currency});

  final Analytics analytics;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    String money(int minor) => context.money(minor, currency);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(money(analytics.revenueMinor), style: text.displaySmall),
        Text(
          'from ${analytics.orderCount} orders by ${analytics.dinerCount} '
          'diners, ${money(analytics.averageOrderMinor)} on average',
          style: text.bodyLarge,
        ),
        const SectionTitle('Sales by day'),
        SalesChart(days: analytics.byDay, currency: currency),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Text('Daily figures'),
          children: [
            for (final day in analytics.byDay.reversed)
              _Row(
                DateFormat.MMMEd().format(day.day),
                '${day.orderCount} orders',
                money(day.revenueMinor),
              ),
          ],
        ),
        const SectionTitle('Best sellers'),
        if (analytics.topDishes.isEmpty) const Text('No sales in this period.'),
        for (final dish in analytics.topDishes)
          _Row(dish.name, '${dish.quantity} sold', money(dish.revenueMinor)),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.count, this.amount);

  final String label;
  final String count;
  final String amount;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        Expanded(flex: 2, child: Text(label)),
        Expanded(child: Text(count, textAlign: TextAlign.end)),
        Expanded(child: Text(amount, textAlign: TextAlign.end)),
      ],
    ),
  );
}

/// Daily revenue as bars. Hover or press a bar for its figures; the same
/// numbers are listed under "Daily figures".
class SalesChart extends StatelessWidget {
  const SalesChart({super.key, required this.days, required this.currency});

  static const _height = 180.0;

  final List<DaySales> days;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final peak = days.fold(0, (highest, day) => max(highest, day.revenueMinor));
    final small = Theme.of(
      context,
    ).textTheme.bodySmall!.copyWith(color: Palette.muted);
    final label = DateFormat.MMMd();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Best day ${context.money(peak, currency)}', style: small),
        const SizedBox(height: 4),
        Container(
          height: _height,
          decoration: const BoxDecoration(
            border: Border(
              top: BorderSide(color: Palette.line),
              bottom: BorderSide(color: Palette.muted),
            ),
          ),
          child: Row(
            children: [
              for (final day in days)
                Expanded(
                  // The whole column responds, not just the painted bar.
                  child: Tooltip(
                    message:
                        '${label.format(day.day)}\n'
                        '${context.money(day.revenueMinor, currency)}\n'
                        '${day.orderCount} orders',
                    triggerMode: TooltipTriggerMode.tap,
                    child: Container(
                      color: Colors.transparent,
                      alignment: Alignment.bottomCenter,
                      padding: const EdgeInsets.symmetric(horizontal: 1),
                      child: Container(
                        constraints: const BoxConstraints(maxWidth: 24),
                        height: peak == 0
                            ? 0
                            : (_height - 2) * day.revenueMinor / peak,
                        decoration: const BoxDecoration(
                          color: Palette.leaf,
                          borderRadius: BorderRadius.vertical(
                            top: Radius.circular(4),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        if (days.isNotEmpty)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label.format(days.first.day), style: small),
              Text(label.format(days.last.day), style: small),
            ],
          ),
      ],
    );
  }
}

class _PromotionForm extends StatefulWidget {
  const _PromotionForm({required this.restaurant});

  final Restaurant restaurant;

  @override
  State<_PromotionForm> createState() => _PromotionFormState();
}

class _PromotionFormState extends State<_PromotionForm> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _message = TextEditingController();

  @override
  void dispose() {
    _title.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (!_form.currentState!.validate()) return;
    await attempt(context, () async {
      final count = await context.read<ConsoleRepository>().sendPromotion(
        widget.restaurant.id,
        _title.text.trim(),
        _message.text.trim(),
      );
      _title.clear();
      _message.clear();
      if (mounted) {
        showMessage(
          context,
          count == 0
              ? 'Sent, but no past diner has agreed to receive offers yet.'
              : 'Sent to $count ${count == 1 ? 'diner' : 'diners'}',
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _form,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Send a promotion'),
        const Text(
          'Reaches past diners who agreed to receive offers, once a day at '
          'most.',
        ),
        const SizedBox(height: 16),
        TextFormField(
          controller: _title,
          maxLength: 100,
          decoration: const InputDecoration(labelText: 'Title'),
          validator: (value) => requiredText(context, value),
        ),
        TextFormField(
          controller: _message,
          maxLength: 500,
          maxLines: 3,
          minLines: 1,
          decoration: const InputDecoration(labelText: 'Message'),
        ),
        const SizedBox(height: 8),
        ActionButton(label: 'Send promotion', outlined: true, onPressed: _send),
      ],
    ),
  );
}
