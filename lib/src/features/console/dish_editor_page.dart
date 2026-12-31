import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../../core/l10n.dart';
import '../../core/money.dart';
import '../../domain/enums.dart';
import '../../domain/menu.dart';
import '../../domain/repositories.dart';
import '../../widgets/async_view.dart';
import '../../widgets/common.dart';

/// Creates or edits a dish. Pops with true when something changed.
class DishEditorPage extends StatefulWidget {
  const DishEditorPage({
    super.key,
    required this.dish,
    required this.categories,
    required this.currency,
  });

  /// An empty id means a new dish.
  final Dish dish;
  final List<MenuCategory> categories;
  final String currency;

  @override
  State<DishEditorPage> createState() => _DishEditorPageState();
}

class _DishEditorPageState extends State<DishEditorPage> {
  static final _languages = languageNames.keys.skip(1).toList();

  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.dish.name);
  late final _description = TextEditingController(
    text: widget.dish.description,
  );
  late final _price = TextEditingController(
    text: _isNew ? '' : Money.toInput(widget.dish.priceMinor, widget.currency),
  );
  late final _calories = TextEditingController(
    text: widget.dish.calories?.toString(),
  );
  late final _video = TextEditingController(text: widget.dish.videoUrl);
  late final _translatedNames = _translationControllers('name');
  late final _translatedDescriptions = _translationControllers('description');
  late final _groups = [
    for (final group in widget.dish.optionGroups)
      _GroupDraft.of(group, widget.currency),
  ];
  late String _categoryId = widget.dish.categoryId;
  late String? _imageUrl = widget.dish.imageUrl;
  late Set<Diet> _dietary = widget.dish.dietary.toSet();
  late Set<Allergen> _allergens = widget.dish.allergens.toSet();
  late bool _isPopular = widget.dish.isPopular;

  bool get _isNew => widget.dish.id.isEmpty;

  Map<String, TextEditingController> _translationControllers(String field) => {
    for (final language in _languages)
      language: TextEditingController(
        text: widget.dish.translations[language]?[field],
      ),
  };

  @override
  void dispose() {
    for (final controller in [
      _name,
      _description,
      _price,
      _calories,
      _video,
      ..._translatedNames.values,
      ..._translatedDescriptions.values,
    ]) {
      controller.dispose();
    }
    for (final group in _groups) {
      group.dispose();
    }
    super.dispose();
  }

  String? _validPrice(String? value) =>
      Money.parse(value ?? '', widget.currency) == null
      ? 'Enter an amount in ${widget.currency}'
      : null;

  Future<void> _pickImage() async {
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 85,
    );
    if (file == null || !mounted) return;
    final name = file.name.toLowerCase();
    final type =
        file.mimeType ??
        (name.endsWith('.png')
            ? 'image/png'
            : name.endsWith('.webp')
            ? 'image/webp'
            : 'image/jpeg');
    await attempt(context, () async {
      final url = await context.read<ConsoleRepository>().uploadImage(
        widget.dish.restaurantId,
        await file.readAsBytes(),
        type,
      );
      if (mounted) setState(() => _imageUrl = url);
    });
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) {
      showMessage(context, 'Check the highlighted fields.');
      return;
    }
    String? optional(TextEditingController controller) =>
        controller.text.trim().isEmpty ? null : controller.text.trim();
    final dish = Dish(
      id: widget.dish.id,
      restaurantId: widget.dish.restaurantId,
      categoryId: _categoryId,
      name: _name.text.trim(),
      description: _description.text.trim(),
      translations: {
        for (final language in _languages)
          language: {
            'name': ?optional(_translatedNames[language]!),
            'description': ?optional(_translatedDescriptions[language]!),
          },
      },
      priceMinor: Money.parse(_price.text, widget.currency)!,
      imageUrl: _imageUrl,
      videoUrl: optional(_video),
      dietary: _dietary.toList(),
      allergens: _allergens.toList(),
      calories: int.tryParse(_calories.text.trim()),
      optionGroups: [for (final group in _groups) group.build(widget.currency)],
      isAvailable: widget.dish.isAvailable,
      isPopular: _isPopular,
      sortOrder: widget.dish.sortOrder,
    );
    final saved = await attempt(
      context,
      () => context.read<ConsoleRepository>().saveDish(dish),
    );
    if (saved && mounted) Navigator.pop(context, true);
  }

  Future<void> _delete() async {
    final isSure = await confirm(
      context,
      question: 'Delete “${widget.dish.name}” and its reviews?',
      action: 'Delete dish',
    );
    if (!isSure || !mounted) return;
    final deleted = await attempt(
      context,
      () => context.read<ConsoleRepository>().deleteDish(widget.dish.id),
    );
    if (deleted && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    const gap = SizedBox(height: 16);
    return Scaffold(
      appBar: AppBar(
        title: Text(_isNew ? 'Add dish' : 'Edit dish'),
        actions: [
          if (!_isNew)
            IconButton(
              tooltip: 'Delete dish',
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: _delete,
            ),
        ],
      ),
      body: Form(
        key: _form,
        // Not a lazy list: every field must exist for validation to see it.
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    controller: _name,
                    maxLength: 100,
                    decoration: const InputDecoration(labelText: 'Name'),
                    validator: (value) => requiredText(context, value),
                  ),
                  TextFormField(
                    controller: _description,
                    maxLength: 1000,
                    maxLines: 3,
                    minLines: 1,
                    decoration: const InputDecoration(labelText: 'Description'),
                  ),
                  TextFormField(
                    controller: _price,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: 'Price',
                      suffixText: widget.currency,
                    ),
                    validator: _validPrice,
                  ),
                  gap,
                  DropdownButtonFormField<String>(
                    initialValue: _categoryId,
                    decoration: const InputDecoration(labelText: 'Section'),
                    items: [
                      for (final category in widget.categories)
                        DropdownMenuItem(
                          value: category.id,
                          child: Text(category.name),
                        ),
                    ],
                    onChanged: (value) => _categoryId = value!,
                  ),
                  const SectionTitle('Photo and video'),
                  if (_imageUrl case final url?) ...[
                    AspectRatio(
                      aspectRatio: 16 / 9,
                      child: DishImage(url: url),
                    ),
                    TextButton(
                      onPressed: () => setState(() => _imageUrl = null),
                      child: const Text('Remove photo'),
                    ),
                  ],
                  ActionButton(
                    label: _imageUrl == null ? 'Add photo' : 'Replace photo',
                    outlined: true,
                    onPressed: _pickImage,
                  ),
                  gap,
                  TextFormField(
                    controller: _video,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(
                      labelText: 'Video link (optional)',
                      helperText: 'A direct https link to an MP4 file',
                    ),
                    validator: (value) {
                      final link = value?.trim() ?? '';
                      final uri = Uri.tryParse(link);
                      return link.isEmpty ||
                              (uri != null &&
                                  uri.isScheme('https') &&
                                  uri.host.isNotEmpty)
                          ? null
                          : 'Enter a link starting with https://';
                    },
                  ),
                  const SectionTitle('Choices'),
                  const Text(
                    'Let diners pick a size, a side or extras. Prices are '
                    'added to the dish price.',
                  ),
                  for (final group in _groups)
                    _GroupEditor(
                      key: ObjectKey(group),
                      group: group,
                      currency: widget.currency,
                      validPrice: _validPrice,
                      onChanged: () => setState(() {}),
                      onRemove: () => setState(() {
                        _groups.remove(group);
                        // Its fields are still mounted until the next frame.
                        WidgetsBinding.instance.addPostFrameCallback(
                          (_) => group.dispose(),
                        );
                      }),
                    ),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      onPressed: () =>
                          setState(() => _groups.add(_GroupDraft())),
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Add choice'),
                    ),
                  ),
                  const SectionTitle('Suitable for'),
                  ChipPicker(
                    values: Diet.values,
                    selected: _dietary,
                    label: l10n.diet,
                    onChanged: (value) => setState(() => _dietary = value),
                  ),
                  const SectionTitle('Contains'),
                  ChipPicker(
                    values: Allergen.values,
                    selected: _allergens,
                    label: l10n.allergen,
                    onChanged: (value) => setState(() => _allergens = value),
                  ),
                  gap,
                  TextFormField(
                    controller: _calories,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Calories (optional)',
                    ),
                    validator: (value) {
                      final input = value?.trim() ?? '';
                      final calories = int.tryParse(input);
                      return input.isEmpty ||
                              (calories != null &&
                                  calories >= 0 &&
                                  calories <= 20000)
                          ? null
                          : 'Enter a whole number up to 20000';
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Mark as popular'),
                    value: _isPopular,
                    onChanged: (value) => setState(() => _isPopular = value),
                  ),
                  const SectionTitle('Translations (optional)'),
                  for (final language in _languages) ...[
                    TextFormField(
                      controller: _translatedNames[language],
                      maxLength: 100,
                      decoration: InputDecoration(
                        labelText: 'Name in ${languageNames[language]}',
                      ),
                    ),
                    TextFormField(
                      controller: _translatedDescriptions[language],
                      maxLength: 1000,
                      maxLines: 3,
                      minLines: 1,
                      decoration: InputDecoration(
                        labelText: 'Description in ${languageNames[language]}',
                      ),
                    ),
                  ],
                  gap,
                  ActionButton(label: 'Save dish', onPressed: _save),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// An option group while it is being edited.
class _GroupDraft {
  _GroupDraft() : id = const Uuid().v4(), options = [_OptionDraft()];

  _GroupDraft.of(OptionGroup group, String currency)
    : id = group.id,
      isRequired = group.isRequired,
      max = group.max,
      options = [
        for (final option in group.options) _OptionDraft.of(option, currency),
      ] {
    name.text = group.name;
  }

  final String id;
  final name = TextEditingController();
  final List<_OptionDraft> options;
  var isRequired = false;
  var max = 1;

  OptionGroup build(String currency) => OptionGroup(
    id: id,
    name: name.text.trim(),
    min: isRequired ? 1 : 0,
    max: max.clamp(1, options.length),
    options: [for (final option in options) option.build(currency)],
  );

  void dispose() {
    name.dispose();
    for (final option in options) {
      option.dispose();
    }
  }
}

class _OptionDraft {
  _OptionDraft() : id = const Uuid().v4();

  _OptionDraft.of(DishOption option, String currency) : id = option.id {
    name.text = option.name;
    price.text = Money.toInput(option.priceMinor, currency);
  }

  final String id;
  final name = TextEditingController();
  final price = TextEditingController(text: '0');

  DishOption build(String currency) => DishOption(
    id: id,
    name: name.text.trim(),
    priceMinor: Money.parse(price.text, currency)!,
  );

  void dispose() {
    name.dispose();
    price.dispose();
  }
}

class _GroupEditor extends StatelessWidget {
  const _GroupEditor({
    super.key,
    required this.group,
    required this.currency,
    required this.validPrice,
    required this.onChanged,
    required this.onRemove,
  });

  final _GroupDraft group;
  final String currency;
  final FormFieldValidator<String> validPrice;
  final VoidCallback onChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Row(
          children: [
            Expanded(
              child: TextFormField(
                controller: group.name,
                decoration: const InputDecoration(
                  labelText: 'Choice, such as “Side”',
                ),
                validator: (value) => requiredText(context, value),
              ),
            ),
            IconButton(
              tooltip: 'Remove choice',
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: onRemove,
            ),
          ],
        ),
        for (final option in group.options)
          Row(
            key: ObjectKey(option),
            spacing: 8,
            children: [
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: TextFormField(
                  controller: option.name,
                  decoration: const InputDecoration(labelText: 'Option'),
                  validator: (value) => requiredText(context, value),
                ),
              ),
              Expanded(
                child: TextFormField(
                  controller: option.price,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(labelText: '+ $currency'),
                  validator: validPrice,
                ),
              ),
              IconButton(
                tooltip: 'Remove option',
                icon: const Icon(Icons.close_rounded),
                onPressed: group.options.length == 1
                    ? null
                    : () {
                        group.options.remove(option);
                        onChanged();
                        WidgetsBinding.instance.addPostFrameCallback(
                          (_) => option.dispose(),
                        );
                      },
              ),
            ],
          ),
        Wrap(
          spacing: 16,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            TextButton.icon(
              onPressed: () {
                group.options.add(_OptionDraft());
                onChanged();
              },
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add option'),
            ),
            FilterChip(
              label: const Text('Required'),
              selected: group.isRequired,
              onSelected: (value) {
                group.isRequired = value;
                onChanged();
              },
            ),
            FilterChip(
              label: const Text('Allow several'),
              selected: group.max > 1,
              onSelected: (value) {
                group.max = value ? 50 : 1;
                onChanged();
              },
            ),
          ],
        ),
      ],
    ),
  );
}
