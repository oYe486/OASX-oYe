import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:oasx/modules/args/index.dart';

ArgumentModel field(String name, dynamic value, List<String> modes) =>
    ArgumentModel.fromJson({
      'name': name,
      'value': value,
      'type': name == 'execution_mode' ? 'enum' : 'string',
      'enumEnum': ['定时执行', '闲时执行', '手动执行'],
      'execution_modes': modes,
    });

ArgsController makeController() {
  final c = ArgsController();
  c.groupsData.value = {
    'scheduler': GroupsModel(
      groupName: 'scheduler',
      members: [
        field('execution_mode', '定时执行', []),
        field('next_run', '2026-10-19 12:00:00', ['定时执行']),
        field('success_interval', '01 00:00:00', ['定时执行']),
        field('idle_goal', '每日目标', ['闲时执行']),
        field('idle_start_minutes', '15', ['闲时执行']),
        field('idle_stop_minutes', '5', ['闲时执行']),
      ],
    ),
  };
  c.groupsName.value = ['scheduler'];
  return c;
}

void main() {
  tearDown(Get.reset);

  test(
    'mode visibility keeps fixed times and supports old backend payloads',
    () {
      final c = makeController();
      final next = c.findArgument('scheduler', 'next_run')!;
      final goal = c.findArgument('scheduler', 'idle_goal')!;
      expect(c.isArgumentVisible('scheduler', next), isTrue);
      expect(c.isArgumentVisible('scheduler', goal), isFalse);
      c.stageArgumentChange('scheduler', 'execution_mode', '闲时执行', 'enum');
      expect(c.isArgumentVisible('scheduler', next), isFalse);
      expect(c.isArgumentVisible('scheduler', goal), isTrue);
      expect(next.value, '2026-10-19 12:00:00');
      c.stageArgumentChange('scheduler', 'execution_mode', '手动执行', 'enum');
      expect(c.isArgumentVisible('scheduler', next), isFalse);
      expect(c.isArgumentVisible('scheduler', goal), isFalse);
      expect(
        c.isArgumentVisible(
          'guild_banquet_time',
          field('run_time_1', '09:00:00', ['定时执行', '闲时执行']),
        ),
        isFalse,
      );
      c.stageArgumentChange('scheduler', 'execution_mode', '定时执行', 'enum');
      expect(c.isArgumentVisible('scheduler', next), isTrue);
      expect(
        c.isArgumentVisible('scheduler', field('legacy', 'value', [])),
        isTrue,
      );
    },
  );

  testWidgets(
    'draft mode switch immediately rebuilds visible scheduler fields',
    (tester) async {
      Get.testMode = true;
      final c = Get.put(makeController());
      await tester.pumpWidget(
        GetMaterialApp(
          home: Scaffold(
            body: Args(
              scriptName: 'demo',
              taskName: 'Orochi',
              groupDraggable: false,
              setArgumentOverride: (_, __, ___, ____, _____, ______) {},
            ),
          ),
        ),
      );
      expect(find.text('next_run'), findsOneWidget);
      expect(find.text('idle_goal'), findsNothing);
      c.stageArgumentChange('scheduler', 'execution_mode', '闲时执行', 'enum');
      await tester.pumpAndSettle();
      expect(find.text('next_run'), findsNothing);
      expect(find.text('success_interval'), findsNothing);
      expect(find.text('idle_goal'), findsOneWidget);
      c.stageArgumentChange('scheduler', 'execution_mode', '手动执行', 'enum');
      await tester.pumpAndSettle();
      expect(find.text('next_run'), findsNothing);
      expect(find.text('success_interval'), findsNothing);
      expect(find.text('idle_goal'), findsNothing);
      c.stageArgumentChange('scheduler', 'execution_mode', '定时执行', 'enum');
      await tester.pumpAndSettle();
      expect(find.text('next_run'), findsOneWidget);
      expect(find.text('idle_goal'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
