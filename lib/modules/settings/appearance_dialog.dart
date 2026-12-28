import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:oasx/config/theme.dart';
import 'package:oasx/service/theme_service.dart';

Future<void> showAppearance(BuildContext context) => showDialog<void>(
  context: context,
  builder: (_) => const AppearanceDialog(),
);

class AppearanceDialog extends StatelessWidget {
  const AppearanceDialog({super.key});

  @override
  Widget build(BuildContext context) {
    final service = Get.find<ThemeService>();
    final c = Theme.of(context).colorScheme;
    return Dialog(
      clipBehavior: Clip.antiAlias,
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 536),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Obx(() {
            final current = service.palette;
            final dark = service.isDarkMode;
            final mode = service.themeMode;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(Icons.palette_outlined, color: c.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '外观主题',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    IconButton(
                      tooltip: '关闭',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded, size: 19),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 7,
                  runSpacing: 6,
                  children: [
                    for (final (m, label, icon) in const [
                      (ThemeMode.light, '浅色', Icons.light_mode_outlined),
                      (ThemeMode.dark, '深色', Icons.dark_mode_outlined),
                      (
                        ThemeMode.system,
                        '跟随系统',
                        Icons.desktop_windows_outlined,
                      ),
                    ])
                      ChoiceChip(
                        selected: m == mode,
                        showCheckmark: false,
                        avatar: Icon(
                          icon,
                          size: 17,
                          color: mode == m ? c.onPrimary : c.onSurfaceVariant,
                        ),
                        label: Text(label),
                        selectedColor: c.primary,
                        labelStyle: TextStyle(
                          color: mode == m ? c.onPrimary : c.onSurface,
                          fontSize: 13,
                        ),
                        onSelected: (_) => service.choose(mode: m),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                LayoutBuilder(
                  builder: (context, box) {
                    final columns = box.maxWidth > 410
                        ? 3
                        : box.maxWidth > 230
                        ? 2
                        : 1;
                    return Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (final p in Appearance.options)
                          SizedBox(
                            width:
                                (box.maxWidth - 10 * (columns - 1)) / columns,
                            child: _Swatch(
                              palette: p,
                              dark: dark,
                              selected: p == current,
                              onTap: () => service.choose(appearance: p),
                            ),
                          ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '选择后自动保存',
                        style: TextStyle(
                          fontSize: 12,
                          color: c.onSurfaceVariant,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => service.choose(
                        appearance: Appearance.classic,
                        mode: ThemeMode.light,
                      ),
                      child: const Text('恢复默认'),
                    ),
                  ],
                ),
              ],
            );
          }),
        ),
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.palette,
    required this.dark,
    required this.selected,
    required this.onTap,
  });
  final Appearance palette;
  final bool dark, selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final tile = Colors.white.withValues(alpha: dark ? .15 : .65);
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: c.surfaceContainerLow,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(15),
          side: BorderSide(
            color: selected ? c.primary : c.outlineVariant,
            width: selected ? 2 : 1,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(5),
            child: Column(
              children: [
                Ink(
                  height: 72,
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(11),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: palette.background(dark),
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 16,
                        alignment: Alignment.topCenter,
                        padding: const EdgeInsets.only(top: 4),
                        decoration: BoxDecoration(
                          color: tile,
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: const Icon(
                          Icons.grid_view_rounded,
                          color: Color(0xff1a2030),
                          size: 10,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Column(
                          children: [
                            Align(
                              alignment: Alignment.centerRight,
                              child: Container(
                                width: 31,
                                height: 10,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(20),
                                  color: palette.seed,
                                ),
                              ),
                            ),
                            for (var i = 0; i < 2; i++)
                              Expanded(
                                child: Container(
                                  margin: const EdgeInsets.only(top: 5),
                                  decoration: BoxDecoration(
                                    color: tile,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(5, 7, 5, 3),
                  child: Row(
                    children: [
                      Icon(
                        Icons.circle,
                        size: 11,
                        color: dark ? palette.start : palette.seed,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          palette.label,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (selected)
                        Icon(
                          Icons.check_circle_rounded,
                          size: 17,
                          color: c.primary,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
