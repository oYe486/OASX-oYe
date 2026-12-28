import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:chinese_font_library/chinese_font_library.dart';

const List<String> _webChineseFontFallback = <String>[
  'PingFang SC',
  'Hiragino Sans GB',
  'Microsoft YaHei',
  'Noto Sans SC',
  'Noto Sans CJK SC',
  'Source Han Sans SC',
  'WenQuanYi Micro Hei',
  'sans-serif',
];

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
    textTheme: _buildTextTheme(brightness).apply(fontFamily: 'Microsoft YaHei'),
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
        fontWeight: FontWeight.bold,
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
      textStyle: const TextStyle(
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

TextTheme _buildTextTheme(Brightness brightness) {
  const baseTheme = TextTheme(
    bodyLarge: TextStyle(),
    bodyMedium: TextStyle(),
    bodySmall: TextStyle(),
    labelLarge: TextStyle(),
    labelMedium: TextStyle(),
    labelSmall: TextStyle(),
    titleLarge: TextStyle(),
    titleMedium: TextStyle(),
    titleSmall: TextStyle(),
  );
  if (kIsWeb) {
    return _applyFontFallback(baseTheme, _webChineseFontFallback);
  }
  return baseTheme
      .apply(fontFamily: 'LatoLato')
      .useSystemChineseFont(brightness);
}

TextTheme _applyFontFallback(TextTheme textTheme, List<String> fallback) {
  return textTheme.copyWith(
    bodyLarge: _applyTextStyleFallback(textTheme.bodyLarge, fallback),
    bodyMedium: _applyTextStyleFallback(textTheme.bodyMedium, fallback),
    bodySmall: _applyTextStyleFallback(textTheme.bodySmall, fallback),
    labelLarge: _applyTextStyleFallback(textTheme.labelLarge, fallback),
    labelMedium: _applyTextStyleFallback(textTheme.labelMedium, fallback),
    labelSmall: _applyTextStyleFallback(textTheme.labelSmall, fallback),
    titleLarge: _applyTextStyleFallback(textTheme.titleLarge, fallback),
    titleMedium: _applyTextStyleFallback(textTheme.titleMedium, fallback),
    titleSmall: _applyTextStyleFallback(textTheme.titleSmall, fallback),
  );
}

TextStyle? _applyTextStyleFallback(TextStyle? style, List<String> fallback) {
  return style?.copyWith(fontFamilyFallback: fallback);
}
