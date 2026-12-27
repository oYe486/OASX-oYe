import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:oasx/modules/args/index.dart';

void main() {
  tearDown(Get.reset);

  for (final type in ['string', 'multi_line', 'integer', 'number']) {
    testWidgets('$type keeps focus and selection across draft updates', (
      tester,
    ) async {
      Get.testMode = true;
      final controller = Get.put(ArgsController());
      controller.isDraftMode.value = true;
      controller.groupsData.value = {
        'settings': GroupsModel(
          groupName: 'settings',
          members: [
            ArgumentModel.fromJson({
              'name': 'value',
              'value': '12',
              'type': type,
            }),
          ],
        ),
      };
      controller.groupsName.value = ['settings'];
      await tester.pumpWidget(
        const GetMaterialApp(
          home: Scaffold(
            body: Args(
              scriptName: 'demo',
              taskName: 'task',
              stagingMode: true,
              groupDraggable: false,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final field = find.byType(TextFormField);
      await tester.tap(field);
      await tester.pump();
      final original = tester.widget<EditableText>(
        find.descendant(of: field, matching: find.byType(EditableText)),
      );
      for (final text in ['123', '1234', '123', '13']) {
        // Simulate a real edit, including moving the cursor into the value.
        final value = TextEditingValue(
          text: text,
          selection: const TextSelection.collapsed(offset: 1),
        );
        tester.testTextInput.updateEditingValue(value);
        await tester.pump(const Duration(milliseconds: 200));
        await tester.pump();

        final current = tester.widget<EditableText>(
          find.descendant(of: field, matching: find.byType(EditableText)),
        );
        expect(current.focusNode, same(original.focusNode));
        expect(current.focusNode.hasFocus, isTrue);
        expect(current.controller.value, value);
        expect(controller.findArgument('settings', 'value')!.value, text);
        expect(controller.hasDraftChanges, isTrue);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      expect(tester.takeException(), isNull);
    });
  }
}
