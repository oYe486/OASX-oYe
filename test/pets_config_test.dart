import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:oasx/modules/args/index.dart';
import 'package:oasx/translation/i18n.dart';

void main() {
  tearDown(Get.reset);

  testWidgets('宠物喂养的庭院事务和一次御魂开关独立编辑', (tester) async {
    Get.testMode = true;
    final controller = Get.put(ArgsController());
    controller.isDraftMode.value = true;
    final fields = [
      ArgumentModel.fromJson({
        'name': 'pets_courtyard_affairs',
        'description': 'pets_courtyard_affairs_help',
        'type': 'boolean',
        'value': false,
      }),
      ArgumentModel.fromJson({
        'name': 'orochi_enable',
        'type': 'boolean',
        'value': true,
      }),
    ];
    controller.groupsData.value = {
      'pets_config': GroupsModel(groupName: 'pets_config', members: fields),
    };
    controller.groupsName.value = ['pets_config'];
    await tester.pumpWidget(
      GetMaterialApp(
        translations: Messages(),
        locale: const Locale('zh', 'CN'),
        home: const Scaffold(
          body: Args(
            scriptName: 'demo',
            taskName: 'Pets',
            stagingMode: true,
            groupDraggable: false,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('执行庭院事务'), findsOneWidget);
    expect(find.text('是否执行一次御魂'), findsOneWidget);
    expect(find.textContaining('一小时'), findsNothing);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer();
    await mouse.moveTo(tester.getCenter(find.text('执行庭院事务')));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(find.textContaining('一小时'), findsOneWidget);
    await mouse.removePointer();
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pumpAndSettle();
    expect(find.textContaining('一小时'), findsNothing);
    await tester.tap(
      find.byKey(
        const ValueKey('argument-help-pets_config-pets_courtyard_affairs'),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.textContaining('一小时'),
      ),
      findsOneWidget,
    );
    Navigator.pop(tester.element(find.byType(AlertDialog)));
    await tester.pumpAndSettle();
    final boxes = find.byType(Checkbox);
    expect(boxes, findsNWidgets(2));
    await tester.tap(boxes.first);
    await tester.pump();
    expect(fields.map((field) => field.value), [true, true]);
    await tester.tap(boxes.last);
    await tester.pump();
    expect(fields.map((field) => field.value), [true, false]);
  });
}
