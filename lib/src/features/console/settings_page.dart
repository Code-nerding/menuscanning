import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../domain/repositories.dart';
import '../../domain/restaurant.dart';
import '../../state/workspace.dart';
import '../../widgets/async_view.dart';
import '../../widgets/common.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.restaurant});

  final Restaurant restaurant;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.restaurant.name);
  late final _slug = TextEditingController(text: widget.restaurant.slug);
  late final _description = TextEditingController(
    text: widget.restaurant.description,
  );
  late final _address = TextEditingController(text: widget.restaurant.address);
  late final _phone = TextEditingController(text: widget.restaurant.phone);
  late final _currency = TextEditingController(
    text: widget.restaurant.currency,
  );
  late final _timezone = TextEditingController(
    text: widget.restaurant.timezone,
  );
  late final _color = TextEditingController(text: widget.restaurant.brandColor);
  late final _tax = TextEditingController(
    text: _percent(widget.restaurant.taxRateBp),
  );
  late final _loyalty = TextEditingController(
    text: _percent(widget.restaurant.loyaltyEarnBp),
  );
  late bool _pricesIncludeTax = widget.restaurant.pricesIncludeTax;
  late bool _acceptsOrders = widget.restaurant.acceptsOrders;
  late bool _isPublished = widget.restaurant.isPublished;

  static String _percent(int basisPoints) =>
      (basisPoints / 100).toStringAsFixed(basisPoints % 100 == 0 ? 0 : 2);

  /// Reads a percentage from 0 to 50 as basis points.
  static int? _basisPoints(String input) {
    final value = double.tryParse(input.trim().replaceFirst(',', '.'));
    if (value == null || value < 0 || value > 50) return null;
    return (value * 100).round();
  }

  @override
  void dispose() {
    for (final controller in [
      _name,
      _slug,
      _description,
      _address,
      _phone,
      _currency,
      _timezone,
      _color,
      _tax,
      _loyalty,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) {
      showMessage(context, 'Check the highlighted fields.');
      return;
    }
    final workspace = context.read<Workspace>();
    final console = context.read<ConsoleRepository>();
    await attempt(context, () async {
      await console.saveRestaurant(
        Restaurant(
          id: widget.restaurant.id,
          organizationId: widget.restaurant.organizationId,
          logoUrl: widget.restaurant.logoUrl,
          name: _name.text.trim(),
          slug: _slug.text.trim(),
          description: _description.text.trim(),
          address: _address.text.trim(),
          phone: _phone.text.trim(),
          currency: _currency.text.trim().toUpperCase(),
          timezone: _timezone.text.trim(),
          brandColor: _color.text.trim(),
          taxRateBp: _basisPoints(_tax.text)!,
          pricesIncludeTax: _pricesIncludeTax,
          loyaltyEarnBp: _basisPoints(_loyalty.text)!,
          acceptsOrders: _acceptsOrders,
          isPublished: _isPublished,
        ),
      );
      await workspace.load();
    }, success: 'Settings saved');
  }

  TextFormField _field(
    TextEditingController controller,
    String label, {
    String? helper,
    int? maxLength,
    String? pattern,
    String problem = 'Fill this in',
    FormFieldValidator<String>? validator,
    ValueChanged<String>? onChanged,
  }) => TextFormField(
    controller: controller,
    maxLength: maxLength,
    decoration: InputDecoration(labelText: label, helperText: helper),
    onChanged: onChanged,
    validator:
        validator ??
        (pattern == null
            ? null
            : (value) => RegExp(pattern).hasMatch(value?.trim() ?? '')
                  ? null
                  : problem),
  );

  String? _validPercent(String? value) =>
      _basisPoints(value ?? '') == null ? 'Enter a percentage up to 50' : null;

  @override
  Widget build(BuildContext context) => Form(
    key: _form,
    // Not a lazy list: every field must exist for validation to see it.
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Take orders'),
                subtitle: const Text('Turn off to pause when you are too busy'),
                value: _acceptsOrders,
                onChanged: (value) => setState(() => _acceptsOrders = value),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Menu is public'),
                subtitle: const Text('Turn off to hide it from diners'),
                value: _isPublished,
                onChanged: (value) => setState(() => _isPublished = value),
              ),
              const SectionTitle('About'),
              _field(
                _name,
                'Name',
                maxLength: 80,
                pattern: r'^.{2,}$',
                problem: 'Use at least 2 characters',
              ),
              _field(
                _slug,
                'Menu address',
                helper: 'The end of your public link, such as umuseke-kitchen',
                maxLength: 60,
                pattern: r'^[a-z0-9]+(-[a-z0-9]+)*$',
                problem: 'Use lowercase letters, numbers and single hyphens',
              ),
              _field(_description, 'Description', maxLength: 500),
              _field(_address, 'Address', maxLength: 200),
              _field(_phone, 'Phone', maxLength: 40),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 12,
                children: [
                  Expanded(
                    child: _field(
                      _color,
                      'Brand colour',
                      helper: 'Such as #1F7A6B',
                      pattern: r'^#[0-9A-Fa-f]{6}$',
                      problem: 'Use a code such as #1F7A6B',
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  Container(
                    width: 56,
                    height: 56,
                    color: colorFromHex(_color.text.trim()),
                  ),
                ],
              ),
              const SectionTitle('Money'),
              _field(
                _currency,
                'Currency',
                helper:
                    'Three letters, such as RWF. Set it before adding '
                    'dishes: prices are not converted.',
                pattern: r'^[A-Za-z]{3}$',
                problem: 'Use a three-letter code',
              ),
              _field(_tax, 'Tax rate (%)', validator: _validPercent),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Menu prices include tax'),
                value: _pricesIncludeTax,
                onChanged: (value) => setState(() => _pricesIncludeTax = value),
              ),
              _field(
                _loyalty,
                'Points back (%)',
                helper: 'Share of spend returned as points. 0 turns it off.',
                validator: _validPercent,
              ),
              _field(
                _timezone,
                'Timezone',
                helper: 'Such as Africa/Kigali; decides when a day starts',
                pattern: r'^\S+$',
              ),
              const SizedBox(height: 8),
              ActionButton(label: 'Save settings', onPressed: _save),
            ],
          ),
        ),
      ),
    ),
  );
}
