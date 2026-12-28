part of 'config_workbench.dart';

class _Desktop extends StatefulWidget {
  const _Desktop(this.host);
  final ConfigWorkbench host;
  @override
  State<_Desktop> createState() => _DesktopState();
}

class _DesktopState extends State<_Desktop> {
  ConfigWorkbench get host => widget.host;
  HomeDashboardController get desk => host.controller;
  final prefs = GetStorage();
  late int layout;
  int page = 0, reset = 0;
  bool managing = false;
  static const nav = ['总览', '任务', '监控', '日志', '统计', '诊断'];
  static const icons = [
    Icons.grid_view_rounded,
    Icons.check_box_rounded,
    Icons.desktop_windows_rounded,
    Icons.article_rounded,
    Icons.bar_chart_rounded,
    Icons.health_and_safety_rounded,
  ];
  @override
  void initState() {
    super.initState();
    layout = prefs.read('v32.side') == true ? 1 : 0;
    desk.setWorkbenchLayoutMode(HomeWorkbenchLayoutMode.threePane);
    page = desk.activeWorkbenchTab.value == HomeWorkbenchTab.tasks ? 1 : 0;
  }

  Future<void> navigate(int i) async {
    if (!await host._confirmDiscardDraft(context) || !mounted) return;
    if (i == 6) {
      Get.toNamed('/settings');
      return;
    }
    desk.clearActiveTask();
    desk.setActiveWorkbenchTabValue(
      i == 1 ? HomeWorkbenchTab.tasks : HomeWorkbenchTab.status,
    );
    desk.setActiveWorkbenchSidebarTabValue(
      i == 4 ? HomeWorkbenchTab.stats : HomeWorkbenchTab.logs,
    );
    setState(() {
      page = i;
      managing = false;
    });
  }

  Future<void> manage() async {
    if (!await host._confirmDiscardDraft(context) || !mounted) return;
    desk.clearActiveTask();
    setState(() => managing = true);
  }

  void restore() {
    for (final id in [
      'list0',
      'list1',
      'below',
      'side',
      'details',
      'compactList',
      'compactVideo',
      'catalog',
    ]) {
      prefs.remove('v32.layout.$id');
    }
    setState(() => reset++);
  }

  Future<void> closeEditor() async {
    if (await host._confirmDiscardDraft(context) && mounted) {
      await desk.closeTaskParameters();
    }
  }

  Future<void> links(ScriptModel? script) async {
    if (!await host._confirmDiscardDraft(context) || !mounted) return;
    if (desk.activeTaskName.value.isNotEmpty) await desk.closeTaskParameters();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('配置联动'),
        content: SizedBox(
          width: 350,
          child: SingleChildScrollView(
            child: Obx(() {
              final on = desk.isLinkModeEnabled.value;
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('联动选中的配置'),
                    value: on,
                    onChanged: (_) {
                      desk.toggleLinkMode();
                      if (!on && script != null) {
                        desk.setScriptLinked(script.name, true);
                      }
                    },
                  ),
                  if (on)
                    for (final s in desk.orderedScripts)
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        value: desk.isScriptLinked(s.name),
                        onChanged: (v) =>
                            desk.setScriptLinked(s.name, v == true),
                        title: Text(s.name),
                        subtitle: s.name == script?.name
                            ? const Text('当前配置')
                            : null,
                      ),
                ],
              );
            }),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              manage();
            },
            child: const Text('管理全部配置'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('完成'),
          ),
        ],
      ),
    );
  }

  Widget picker(
    BuildContext context,
    ScriptModel? script, {
    bool mini = false,
  }) {
    final offline = desk.isStartupConnectionFailed.value;
    return PopupMenuButton<String>(
      tooltip: '切换或管理配置',
      offset: const Offset(0, 38),
      constraints: const BoxConstraints(minWidth: 218, maxWidth: 290),
      itemBuilder: (_) => [
        for (final s in desk.orderedScripts)
          glassAction(
            '@${s.name}',
            s.name,
            Icons.folder_open_rounded,
            selected: s.name == script?.name,
          ),
        if (desk.orderedScripts.isNotEmpty) const PopupMenuDivider(),
        for (final (id, label, icon) in const [
          ('manage', '管理配置与排序', Icons.sort_rounded),
          ('new', '新建配置', Icons.add_circle_outline_rounded),
          ('copy', '复制当前配置', Icons.content_copy_rounded),
          ('refresh', '刷新连接', Icons.refresh_rounded),
          ('server', '后端服务', Icons.dns_outlined),
        ])
          if (script != null || id != 'copy') glassAction(id, label, icon),
      ],
      onSelected: (id) async {
        if (id == 'manage') {
          await manage();
          return;
        }
        if (!await host._confirmDiscardDraft(context) || !mounted) return;
        desk.clearActiveTask();
        if (id.startsWith('@')) {
          desk.setActiveScript(id.substring(1));
          return;
        }
        if (id == 'new') host.onAddScriptTap();
        if (id == 'server') Get.toNamed('/server');
        if (id == 'refresh') host.onRefreshScriptsTap();
        if (id == 'copy' && script != null && context.mounted) {
          final name = await showAddConfigDialog(
            context,
            copyFrom: script.name,
            onSubmitDone: desk.syncWorkspaceState,
          );
          if (name != null && name.isNotEmpty) desk.setActiveScript(name);
        }
      },
      child: Glass(
        radius: 28,
        padding: EdgeInsets.symmetric(horizontal: mini ? 5 : 13, vertical: 7),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!mini) ...[dot(!offline), const SizedBox(width: 9)],
            Flexible(
              child: Text(
                script?.name ?? '选择配置',
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
            ),
            if (!mini && MediaQuery.sizeOf(context).width > 980)
              Text(
                offline ? '   已断开' : '   服务已连接',
                style: TextStyle(fontSize: 11, color: muted(context)),
              ),
            const SizedBox(width: 6),
            const Icon(Icons.keyboard_arrow_down, size: 17),
          ],
        ),
      ),
    );
  }

  Widget caption(BuildContext c, ScriptModel? script) => WindowsCaptionBar(
    brightness: Theme.of(c).brightness,
    content: LayoutBuilder(
      builder: (context, b) {
        if (b.maxWidth < 540) {
          return Row(
            children: [
              if (b.maxWidth >= 200) ...[
                const SizedBox(width: 6),
                DragToMoveArea(
                  child: Image.asset(
                    'assets/images/oasx_sticker.png',
                    width: 36,
                    height: 36,
                  ),
                ),
              ],
              if (managing)
                GIcon(Icons.arrow_back, '返回工作台', () => navigate(0))
              else
                Expanded(
                  flex: 4,
                  child: Obx(() => picker(c, script, mini: b.maxWidth < 220)),
                ),
              const Expanded(child: DragToMoveArea(child: SizedBox.expand())),
              if (b.maxWidth > 340)
                GIcon(Icons.link, '配置联动', () => links(script)),
              PopupMenuButton<int>(
                tooltip: '工作台选项',
                icon: const Icon(Icons.more_horiz),
                padding: EdgeInsets.zero,
                onSelected: (id) {
                  if (id == 0) restore();
                  if (id == 1) links(script);
                  if (id == 2) Get.find<ThemeService>().switchTheme();
                  if (id == 3) manage();
                  if (id == 4) showAppearance(c);
                },
                constraints: const BoxConstraints(minWidth: 180, maxWidth: 245),
                itemBuilder: (_) => [
                  glassAction(0, '重置布局', Icons.dashboard_customize_outlined),
                  glassAction(1, '配置联动', Icons.link_rounded),
                  glassAction(4, '外观主题', Icons.palette_outlined),
                  glassAction(2, '切换明暗主题', Icons.contrast_rounded),
                  glassAction(3, '配置管理', Icons.folder_open_rounded),
                ],
              ),
            ],
          );
        }
        final wide = b.maxWidth > 760;
        return Row(
          children: [
            const SizedBox(width: 15),
            DragToMoveArea(
              child: Row(
                children: [
                  Image.asset(
                    'assets/images/oasx_sticker.png',
                    height: 39,
                    width: 40,
                  ),
                  if (b.maxWidth > 520) ...[
                    const SizedBox(width: 9),
                    const Text(
                      'OASX',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                      ),
                    ),
                    if (wide)
                      Text(
                        '  V3.2',
                        style: TextStyle(color: muted(c), fontSize: 11),
                      ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 13),
            Flexible(flex: 4, child: Obx(() => picker(c, script))),
            const Expanded(child: DragToMoveArea(child: SizedBox.expand())),
            if (managing)
              capsule(c, '返回工作台', Icons.arrow_back_rounded, () => navigate(0))
            else if (page == 0) ...[
              segments(c, ['上下', '并排'], layout, (v) {
                setState(() => layout = v);
                prefs.write('v32.side', v == 1);
              }),
              GIcon(Icons.restart_alt_rounded, '重置布局', restore),
            ],
            const Expanded(child: DragToMoveArea(child: SizedBox.expand())),
            Obx(
              () => capsule(
                c,
                wide
                    ? (desk.isLinkModeEnabled.value
                          ? '联动 ${desk.validLinkedScripts.length}'
                          : '配置联动')
                    : '',
                Icons.link,
                () => links(script),
                primary: desk.isLinkModeEnabled.value,
                height: 34,
              ),
            ),
            const SizedBox(width: 10),
            if (b.maxWidth >= 850)
              Tooltip(
                message: '外观主题',
                child: capsule(
                  c,
                  '外观主题',
                  Icons.palette_outlined,
                  () => showAppearance(c),
                  height: 34,
                ),
              )
            else
              GIcon(Icons.palette_outlined, '外观主题', () => showAppearance(c)),
            GIcon(
              Icons.contrast_rounded,
              '切换明暗主题',
              () => Get.find<ThemeService>().switchTheme(),
            ),
          ],
        );
      },
    ),
  );
  Widget rail(BuildContext c, bool compact) {
    Widget item(int i) {
      final active = i == page;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Material(
          color: active ? ink : Colors.transparent,
          elevation: active ? 7 : 0,
          shadowColor: const Color(0x88334160),
          borderRadius: BorderRadius.circular(17),
          child: InkWell(
            borderRadius: BorderRadius.circular(17),
            onTap: () => navigate(i),
            child: SizedBox(
              width: compact ? 41 : 56,
              height: compact ? 45 : 56,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    i == 6 ? Icons.settings_rounded : icons[i],
                    size: 20,
                    color: active ? Colors.white : muted(c),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    i == 6 ? '设置' : nav[i],
                    style: TextStyle(
                      fontSize: 12,
                      color: active ? Colors.white : muted(c),
                      fontWeight: active ? FontWeight.bold : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    if (compact) {
      return SizedBox(
        height: 57,
        child: Glass(
          radius: 18,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            children: [
              for (int i = 0; i <= 6; i++)
                Expanded(
                  child: FittedBox(fit: BoxFit.scaleDown, child: item(i)),
                ),
            ],
          ),
        ),
      );
    }
    return SizedBox(
      width: 71,
      child: Glass(
        radius: 24,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: EdgeInsets.zero,
                children: [for (int i = 0; i < nav.length; i++) item(i)],
              ),
            ),
            item(6),
          ],
        ),
      ),
    );
  }

  Widget _wideContent(Widget child, double minimum) => LayoutBuilder(
    builder: (context, b) {
      if (b.maxWidth >= minimum) return child;
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(width: minimum, child: child),
      );
    },
  );
  Widget body(BuildContext c, ScriptModel? script, bool compact) {
    if (managing) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 10, bottom: 10),
            child: titleText('配置管理'),
          ),
          Expanded(child: host._classic(c)),
        ],
      );
    }
    final offline = desk.isStartupConnectionFailed.value;
    return Flex(
      direction: compact ? Axis.vertical : Axis.horizontal,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        rail(c, compact),
        SizedBox(width: compact ? 0 : 14, height: compact ? 5 : 0),
        Expanded(
          child: script == null || offline
              ? Glass(
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          offline
                              ? Icons.cloud_off_rounded
                              : Icons.add_box_rounded,
                          size: 42,
                          color: accent(c),
                        ),
                        const SizedBox(height: 12),
                        titleText(offline ? '尚未连接后端' : '添加第一个配置'),
                        const SizedBox(height: 18),
                        Wrap(
                          spacing: 10,
                          children: [
                            capsule(
                              c,
                              '服务设置',
                              Icons.settings_ethernet,
                              () => Get.toNamed('/server'),
                            ),
                            capsule(
                              c,
                              offline ? '重新连接' : '新建配置',
                              offline ? Icons.refresh : Icons.add,
                              offline
                                  ? host.onRefreshScriptsTap
                                  : host.onAddScriptTap,
                              primary: true,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                )
              : Stack(
                  fit: StackFit.expand,
                  children: [
                    Offstage(
                      offstage: ![0, 2, 3].contains(page),
                      child: _Overview(
                        key: ValueKey(script.name),
                        owner: this,
                        script: script,
                        mode: page,
                        side: layout == 1,
                        reset: reset,
                      ),
                    ),
                    if (page == 1)
                      _wideContent(
                        _Catalog(
                          key: ValueKey('tasks-${script.name}'),
                          owner: this,
                          script: script,
                          reset: reset,
                        ),
                        640,
                      ),
                    if (page == 4)
                      _wideContent(
                        const Glass(
                          padding: EdgeInsets.all(14),
                          child: ScriptStatisticsPanel(),
                        ),
                        540,
                      ),
                    if (page == 5)
                      Glass(
                        padding: const EdgeInsets.all(10),
                        child: DiagnosticCenter(
                          key: ValueKey(script.name),
                          script: script.name,
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => GlassBackground(
    child: Builder(
      builder: (c) => LayoutBuilder(
        builder: (context, b) {
          final width = b.maxWidth;
          final compact = width < 718;
          final height = b.maxHeight;
          final minimum = compact ? 610.0 : 440.0;
          final content = SizedBox(
            width: width,
            height: height,
            child: Obx(() {
              final script = desk.activeScriptModel;
              final editing =
                  script != null &&
                  !managing &&
                  desk.activeTaskName.value.isNotEmpty;
              return Stack(
                fit: StackFit.expand,
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      compact ? 6 : 16,
                      compact ? 52 : 59,
                      compact ? 6 : 17,
                      compact ? 6 : 16,
                    ),
                    child: LayoutBuilder(
                      builder: (ctx, box) {
                        final workspace = body(c, script, compact);
                        if (box.maxHeight >= minimum ||
                            managing ||
                            page == 2 ||
                            page == 3) {
                          return workspace;
                        }
                        return SingleChildScrollView(
                          child: SizedBox(height: minimum, child: workspace),
                        );
                      },
                    ),
                  ),
                  Align(
                    alignment: Alignment.topCenter,
                    child: caption(c, script),
                  ),
                  if (editing) ...[
                    Positioned.fill(
                      top: 50,
                      child: ModalBarrier(
                        color: const Color(0x420e1631),
                        onDismiss: closeEditor,
                      ),
                    ),
                    Positioned(
                      top: 54,
                      right: 12,
                      bottom: 12,
                      width: compact
                          ? width - 24
                          : (width * .60).clamp(590.0, 880.0),
                      child: Material(
                        elevation: 18,
                        color: Theme.of(c).colorScheme.surface,
                        borderRadius: BorderRadius.circular(24),
                        clipBehavior: Clip.antiAlias,
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(
                              color: Colors.white.withValues(
                                alpha: night(c) ? .15 : .85,
                              ),
                            ),
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: night(c)
                                  ? [
                                      Appearance.of(
                                        c,
                                      ).tint(const Color(0xff192542), .2),
                                      Theme.of(c).colorScheme.surface,
                                    ]
                                  : [
                                      Color.lerp(
                                        Appearance.of(c).start,
                                        Colors.white,
                                        .74,
                                      )!,
                                      Theme.of(c).colorScheme.surface,
                                      Color.lerp(
                                        Appearance.of(c).end,
                                        Colors.white,
                                        .73,
                                      )!,
                                    ],
                            ),
                          ),
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                          child: _wideContent(
                            TaskParameterPanel(
                              controller: desk,
                              scriptModel: script,
                              onBack: closeEditor,
                            ),
                            550,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              );
            }),
          );
          return content;
        },
      ),
    ),
  );
}
