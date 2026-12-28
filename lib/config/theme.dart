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

/// Stable IDs are persisted independently from the display names.
class Appearance extends ThemeExtension<Appearance> {
  const Appearance(this.id, this.label, this.seed, this.start, this.end);
  final String id, label;
  final Color seed, start, end;
  static const classic = Appearance(
    'classic',
    '晴空',
    Color(0xff5062d5),
    Color(0xff86b3ed),
    Color(0xffffdfbb),
  );
  static const options = [
    classic,
    Appearance(
      'jade',
      '青竹',
      Color(0xff117762),
      Color(0xff79cfba),
      Color(0xffe6edb5),
    ),
    Appearance(
      'lilac',
      '藤紫',
      Color(0xff7850ba),
      Color(0xffb8a2ef),
      Color(0xffffd7eb),
    ),
    Appearance(
      'rose',
      '樱霞',
      Color(0xffb74169),
      Color(0xfff1a5c0),
      Color(0xffffe0bf),
    ),
    Appearance(
      'amber',
      '秋枫',
      Color(0xffa05219),
      Color(0xfff4b475),
      Color(0xffffe7ab),
    ),
    Appearance(
      'slate',
      '雾灰',
      Color(0xff4b6178),
      Color(0xffa6b6c7),
      Color(0xffd9dfe5),
    ),
  ];
  static Appearance of(BuildContext context) =>
      Theme.of(context).extension<Appearance>() ?? classic;

  List<Color> background(bool dark) {
    if (this == classic) {
      return dark
          ? const [Color(0xff243f66), Color(0xff182343), Color(0xff30233c)]
          : [start, const Color(0xffc3d1ee), const Color(0xffe3e2ed), end];
    }
    if (dark) {
      const base = Color(0xff121625);
      return [
        Color.lerp(base, seed, .56)!,
        Color.lerp(base, seed, .15)!,
        Color.lerp(base, end, .16)!,
      ];
    }
    return [
      start,
      Color.lerp(start, Colors.white, .48)!,
      Color.lerp(start, end, .65)!,
      end,
    ];
  }

  Color tint(Color original, double amount) =>
      this == classic ? original : Color.lerp(original, seed, amount)!;
  @override
  Appearance copyWith() => this;
  @override
  Appearance lerp(Appearance? other, double t) =>
      other == null || t < .5 ? this : other;
}

final lightTheme = desktopTheme(Brightness.light);
final darkTheme = desktopTheme(Brightness.dark);

ThemeData desktopTheme(
  Brightness brightness, [
  Appearance palette = Appearance.classic,
]) {
  final dark = brightness == Brightness.dark;
  final primary = palette == Appearance.classic
      ? (dark ? const Color(0xffadbcff) : const Color(0xff4054c0))
      : dark
      ? Color.lerp(palette.start, Colors.white, .32)!
      : palette.seed;
  final surface = dark
      ? palette.tint(const Color(0xff212c49), .17)
      : palette.tint(const Color(0xfff7faff), .035);
  final text = dark ? const Color(0xfff0f4ff) : const Color(0xff1a2030);
  final scheme =
      ColorScheme.fromSeed(
        seedColor: palette.seed,
        brightness: brightness,
      ).copyWith(
        primary: primary,
        surface: surface,
        onSurface: text,
        surfaceContainerLow: dark
            ? palette.tint(const Color(0xff273453), .22)
            : palette.tint(const Color(0xffeef3fc), .07),
        surfaceContainerHighest: dark
            ? palette.tint(const Color(0xff3a496d), .22)
            : palette.tint(const Color(0xffdfe9fb), .07),
        onSurfaceVariant: dark
            ? const Color(0xffbfcee9)
            : const Color(0xff50617e),
        outlineVariant: dark
            ? palette.tint(const Color(0xff46587b), .22)
            : palette.tint(const Color(0xffcedbf1), .07),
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
  final panel =
      (dark ? palette.tint(const Color(0xff344264), .22) : Colors.white)
          .withValues(alpha: .62);
  const shadow = Color(0x49304065);
  return base.copyWith(
    scaffoldBackgroundColor: surface,
    canvasColor: surface,
    extensions: [palette],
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
            ? palette.seed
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
        backgroundColor: palette.seed,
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
