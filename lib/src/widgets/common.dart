import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show toBeginningOfSentenceCase;

import '../core/l10n.dart';
import '../core/theme.dart';

/// Keeps pages readable on wide screens.
class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.children, this.maxWidth = 640});

  final List<Widget> children;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final side = ((constraints.maxWidth - maxWidth) / 2).clamp(
        16.0,
        double.infinity,
      );
      return ListView(
        padding: EdgeInsets.fromLTRB(side, 16, side, 32),
        children: children,
      );
    },
  );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 8),
    child: Semantics(
      header: true,
      child: Text(text, style: Theme.of(context).textTheme.titleLarge),
    ),
  );
}

class DishImage extends StatelessWidget {
  const DishImage({super.key, required this.url, this.size});

  final String url;

  /// Square side; fills its parent when null.
  final double? size;

  @override
  Widget build(BuildContext context) {
    const placeholder = ColoredBox(color: Palette.mist);
    final image = url.startsWith('data:')
        ? Image.memory(
            UriData.parse(url).contentAsBytes(),
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => placeholder,
          )
        : CachedNetworkImage(
            imageUrl: url,
            fit: BoxFit.cover,
            placeholder: (_, _) => placeholder,
            errorWidget: (_, _, _) => placeholder,
          );
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: SizedBox(width: size, height: size, child: image),
    );
  }
}

class Stars extends StatelessWidget {
  const Stars({super.key, required this.rating, this.onChanged});

  final int rating;
  final ValueChanged<int>? onChanged;

  @override
  Widget build(BuildContext context) {
    Icon star(int value) => Icon(
      value <= rating ? Icons.star_rounded : Icons.star_outline_rounded,
      color: Palette.leaf,
      size: onChanged == null ? 18 : 36,
    );
    if (onChanged == null) {
      return Semantics(
        label: context.l10n.starsCount(rating),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [for (var i = 1; i <= 5; i++) star(i)],
        ),
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 1; i <= 5; i++)
          IconButton(
            tooltip: context.l10n.starsCount(i),
            onPressed: () => onChanged!(i),
            icon: star(i),
          ),
      ],
    );
  }
}

/// Toggles membership of [selected], one chip per value.
class ChipPicker<T> extends StatelessWidget {
  const ChipPicker({
    super.key,
    required this.values,
    required this.selected,
    required this.label,
    required this.onChanged,
  });

  final List<T> values;
  final Set<T> selected;
  final String Function(T) label;
  final ValueChanged<Set<T>> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final value in values)
        FilterChip(
          label: Text(toBeginningOfSentenceCase(label(value))),
          selected: selected.contains(value),
          onSelected: (on) => onChanged(
            on ? {...selected, value} : ({...selected}..remove(value)),
          ),
        ),
    ],
  );
}

String? requiredText(BuildContext context, String? value) =>
    (value?.trim() ?? '').isEmpty ? context.l10n.requiredField : null;

String? emailText(BuildContext context, String? value) =>
    RegExp(r'^\S+@\S+\.\S+$').hasMatch(value?.trim() ?? '')
    ? null
    : context.l10n.invalidEmail;
