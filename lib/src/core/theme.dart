import 'package:flutter/material.dart';

/// Colours and type. Orange is the brand; leaf green carries text and
/// structure so orange can stay reserved for the next thing to do.
abstract final class Palette {
  static const orange = Color(0xFFFE6D00);
  static const leaf = Color(0xFF12352B);
  static const mist = Color(0xFFEAF1EE);
  static const line = Color(0xFFCBD9D3);
  static const muted = Color(0xFF52685F);
  static const danger = Color(0xFFB3261E);
}

const displayFont = 'Barlow Semi Condensed';

/// Parses `#RRGGBB`, falling back to the MenuScan brand colour.
Color colorFromHex(String hex) {
  final match = RegExp(r'^#([0-9a-fA-F]{6})$').firstMatch(hex);
  return match == null
      ? Palette.orange
      : Color(0xFF000000 | int.parse(match[1]!, radix: 16));
}

/// Dark or light text, whichever contrasts more with [background].
Color textOn(Color background) {
  double contrast(Color text) {
    final a = background.computeLuminance() + 0.05;
    final b = text.computeLuminance() + 0.05;
    return a > b ? a / b : b / a;
  }

  return contrast(Palette.leaf) >= contrast(Colors.white)
      ? Palette.leaf
      : Colors.white;
}

/// The app theme, tinted with a restaurant's own colour on its pages.
ThemeData buildTheme({Color brand = Palette.orange}) {
  final scheme = ColorScheme.fromSeed(
    seedColor: brand,
    primary: brand,
    onPrimary: textOn(brand),
    surface: Colors.white,
    onSurface: Palette.leaf,
    onSurfaceVariant: Palette.muted,
    outline: Palette.muted,
    outlineVariant: Palette.line,
    onSecondaryContainer: Palette.leaf,
    surfaceContainerHighest: Palette.mist,
    error: Palette.danger,
  );
  final base = ThemeData(colorScheme: scheme, fontFamily: 'Barlow');
  TextStyle display(TextStyle? style, FontWeight weight) =>
      style!.copyWith(fontFamily: displayFont, fontWeight: weight, height: 1.1);
  final text = base.textTheme
      .copyWith(
        displaySmall: display(base.textTheme.displaySmall, FontWeight.w700),
        headlineMedium: display(base.textTheme.headlineMedium, FontWeight.w700),
        headlineSmall: display(base.textTheme.headlineSmall, FontWeight.w700),
        titleLarge: display(base.textTheme.titleLarge, FontWeight.w600),
        titleMedium: base.textTheme.titleMedium!.copyWith(
          fontWeight: FontWeight.w600,
        ),
        titleSmall: base.textTheme.titleSmall!.copyWith(
          fontWeight: FontWeight.w600,
        ),
        bodyLarge: base.textTheme.bodyLarge!.copyWith(height: 1.4),
        bodyMedium: base.textTheme.bodyMedium!.copyWith(height: 1.4),
      )
      .apply(bodyColor: Palette.leaf, displayColor: Palette.leaf);
  const buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(8)),
  );
  const buttonSize = Size(64, 48);

  return base.copyWith(
    textTheme: text,
    scaffoldBackgroundColor: Colors.white,
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.white,
      foregroundColor: Palette.leaf,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: text.titleLarge,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: buttonSize,
        shape: buttonShape,
        textStyle: text.titleMedium,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: buttonSize,
        shape: buttonShape,
        foregroundColor: Palette.leaf,
        textStyle: text.titleMedium,
      ),
    ),
    // A tenant's colour may be too pale to read as text, so links stay green.
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: Palette.leaf,
        textStyle: text.titleSmall,
      ),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(8)),
      ),
      floatingLabelStyle: TextStyle(color: Palette.leaf),
    ),
    dividerTheme: const DividerThemeData(color: Palette.line, space: 1),
    chipTheme: ChipThemeData(
      backgroundColor: Colors.white,
      selectedColor: Palette.leaf,
      checkmarkColor: Colors.white,
      side: const BorderSide(color: Palette.line),
      // Chips resolve the state of the colour, not of the whole style.
      labelStyle: text.bodyMedium!.copyWith(
        color: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? Colors.white
              : Palette.leaf,
        ),
      ),
    ),
    navigationBarTheme: const NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: Palette.mist,
    ),
    navigationRailTheme: const NavigationRailThemeData(
      backgroundColor: Colors.white,
      indicatorColor: Palette.mist,
    ),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Palette.leaf,
    ),
  );
}
