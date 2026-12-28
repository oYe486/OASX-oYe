import 'package:flutter/material.dart';

const bodyFont = 'Noto Sans SC';
const bodyFallback = ['Source Han Sans CN', 'Microsoft YaHei', 'sans-serif'];
const headingStyle = TextStyle(
  fontFamily: 'Noto Serif SC',
  fontFamilyFallback: ['Source Han Serif SC', 'SimSun', ...bodyFallback],
  fontWeight: FontWeight.w600,
  fontVariations: [FontVariation.weight(600)],
  letterSpacing: 0.8,
);

/// 用枚举太麻烦了
enum ColorSeed {
  baseColor('M3 Baseline', Color(0xff6750a4)),
  indigo('Indigo', Colors.indigo),
  blue('Blue', Colors.blue),
  teal('Teal', Colors.teal),
  green('Green', Colors.green),
  yellow('Yellow', Colors.yellow),
  orange('Orange', Colors.orange),
  deepOrange('Deep Orange', Colors.deepOrange),
  pink('Pink', Colors.pink);

  const ColorSeed(this.label, this.color);
  final String label;
  final Color color;
}

const Map<String, Color> colorSeedMap = {
  'M3 Baseline': Color(0xff6750a4),
  'Indigo': Colors.indigo,
  'Blue': Colors.blue,
  'Teal': Colors.teal,
  'Green': Colors.green,
  'Yellow': Colors.yellow,
  'Orange': Colors.orange,
  'Deep Orange': Colors.deepOrange,
  'Pink': Colors.pink,
};

final lightTheme = desktopTheme(Brightness.light);
final darkTheme = desktopTheme(Brightness.dark);

ThemeData desktopTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final primary = dark ? const Color(0xffadbcff) : const Color(0xff4054c0);
  final surface = dark ? const Color(0xff212c49) : const Color(0xfff7faff);
  final text = dark ? const Color(0xfff0f4ff) : const Color(0xff1a2030);
  final scheme =
      ColorScheme.fromSeed(
        seedColor: const Color(0xff5062d5),
        brightness: brightness,
      ).copyWith(
        primary: primary,
        surface: surface,
        onSurface: text,
        surfaceContainerLow: dark
            ? const Color(0xff273453)
            : const Color(0xffeef3fc),
        surfaceContainerHighest: dark
            ? const Color(0xff3a496d)
            : const Color(0xffdfe9fb),
        onSurfaceVariant: dark
            ? const Color(0xffbfcee9)
            : const Color(0xff50617e),
        outlineVariant: dark
            ? const Color(0xff46587b)
            : const Color(0xffcedbf1),
      );
  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    fontFamily: bodyFont,
    fontFamilyFallback: bodyFallback,
    textTheme: const TextTheme(
      headlineLarge: headingStyle,
      headlineMedium: headingStyle,
      headlineSmall: headingStyle,
      titleLarge: headingStyle,
      titleMedium: headingStyle,
      // Set the weight axis explicitly for the Windows variable fonts.
      bodyMedium: TextStyle(
        fontSize: 14,
        letterSpacing: 0,
        fontVariations: [FontVariation.weight(400)],
      ),
      bodyLarge: TextStyle(fontVariations: [FontVariation.weight(400)]),
      bodySmall: TextStyle(fontVariations: [FontVariation.weight(400)]),
      labelLarge: TextStyle(fontVariations: [FontVariation.weight(500)]),
      labelMedium: TextStyle(fontVariations: [FontVariation.weight(500)]),
      labelSmall: TextStyle(fontVariations: [FontVariation.weight(500)]),
    ),
  );
  final rim = BorderSide(
    color: Colors.white.withValues(alpha: dark ? .15 : .88),
  );
  RoundedRectangleBorder shape(double radius) => RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(radius),
    side: rim,
  );
  final field = OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: BorderSide(color: primary.withValues(alpha: .14)),
  );
  final panel = (dark ? const Color(0xff344264) : Colors.white).withValues(
    alpha: .62,
  );
  const shadow = Color(0x49304065);
  return base.copyWith(
    scaffoldBackgroundColor: surface,
    canvasColor: surface,
    primaryColor: primary,
    appBarTheme: AppBarTheme(
      backgroundColor: surface,
      foregroundColor: text,
      elevation: 0,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: surface,
      shape: shape(24),
      elevation: 14,
      shadowColor: shadow,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: base.textTheme.titleLarge?.copyWith(
        fontSize: 18,
        color: text,
        fontWeight: FontWeight.w600,
      ),
      contentTextStyle: base.textTheme.bodyMedium?.copyWith(
        height: 1.55,
        color: scheme.onSurfaceVariant,
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: surface,
      shape: shape(17),
      shadowColor: shadow,
      elevation: 10,
      surfaceTintColor: Colors.transparent,
      textStyle: base.textTheme.bodyMedium?.copyWith(fontSize: 13),
    ),
    cardTheme: CardThemeData(
      shape: shape(19),
      color: panel,
      elevation: 0,
      margin: EdgeInsets.zero,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: surface,
      shape: shape(23),
      clipBehavior: Clip.antiAlias,
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: panel,
      selectedColor: scheme.primaryContainer,
      shape: const StadiumBorder(),
      side: BorderSide(color: primary.withValues(alpha: .14)),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      side: BorderSide(color: scheme.onSurfaceVariant, width: 1.4),
    ),
    switchTheme: SwitchThemeData(
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.disabled)
            ? null
            : states.contains(WidgetState.selected)
            ? const Color(0xff5062d5)
            : scheme.onSurfaceVariant.withValues(alpha: .28),
      ),
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.disabled) ? null : Colors.white,
      ),
    ),
    listTileTheme: ListTileThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      iconColor: scheme.onSurfaceVariant,
      selectedTileColor: primary.withValues(alpha: .11),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        side: WidgetStatePropertyAll(rim),
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? const Color(0xff1a2030)
              : panel,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? Colors.white : null,
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: const Color(0xff5062d5),
        foregroundColor: Colors.white,
        shape: const StadiumBorder(),
      ),
    ),
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 350),
      decoration: BoxDecoration(
        color: const Color(0xf2202941),
        borderRadius: BorderRadius.circular(12),
      ),
      textStyle: base.textTheme.bodyMedium!.copyWith(
        color: Colors.white,
        fontSize: 13,
        height: 1.45,
      ),
      constraints: const BoxConstraints(maxWidth: 380),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    ),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      filled: true,
      fillColor: panel,
      contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
      border: field,
      enabledBorder: field,
      focusedBorder: field.copyWith(
        borderSide: BorderSide(color: primary, width: 1.5),
      ),
      errorBorder: field.copyWith(borderSide: BorderSide(color: scheme.error)),
    ),
    dividerTheme: DividerThemeData(
      color: scheme.outlineVariant.withValues(alpha: .65),
      thickness: 1,
    ),
  );
}
