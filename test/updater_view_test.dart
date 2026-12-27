import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oasx/api/update_info_model.dart';
import 'package:oasx/modules/home/updater_view.dart';
import 'package:oasx/translation/i18n_content.dart';

void main() {
  test(
    'failure and partial payloads preserve reasons without null assertions',
    () {
      for (final payload in [
        null,
        'bad',
        {'state': 'error', 'error': 'fetch failed'},
      ]) {
        expect(UpdateInfoModel.fromJson(payload).hasError, isTrue);
      }
      final blocked = UpdateInfoModel.fromJson({
        'is_update': false,
        'update_available': true,
        'dirty': true,
        'reason': '存在本地修改',
        'current_commit': ['short'],
        'commit': [
          null,
          ['short'],
        ],
      });
      expect(blocked.statusText, '存在本地修改');
      expect(blocked.canUpdate, isFalse);
      expect(blocked.currentCommit, isEmpty);
      expect(blocked.commit, isEmpty);
    },
  );

  testWidgets('blocked check shows reason and never claims latest version', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UpdaterView(
            loadInfo: () async => UpdateInfoModel(
              dirty: true,
              updateAvailable: true,
              reason: '存在本地修改',
              state: 'checked',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('存在本地修改'), findsOneWidget);
    expect(find.text('当前已是最新版本'), findsNothing);
    final button = tester.widget<TextButton>(
      find.widgetWithText(TextButton, I18n.executeUpdate),
    );
    expect(button.onPressed, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'network error can be retried and ordinary rebuild does not fetch again',
    (tester) async {
      var calls = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: UpdaterView(
              loadInfo: () async {
                calls++;
                if (calls == 1) throw StateError('offline');
                return UpdateInfoModel(state: 'checked');
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('offline'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pump();
      expect(calls, 1);
      await tester.tap(find.text('刷新更新信息'));
      await tester.pumpAndSettle();
      expect(calls, 2);
      expect(find.text('当前已是最新版本'), findsOneWidget);
    },
  );

  testWidgets(
    'execute waits, disables duplicate clicks and shows structured failure',
    (tester) async {
      final result = Completer<UpdateInfoModel>();
      var executions = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: UpdaterView(
              loadInfo: () async =>
                  UpdateInfoModel(isUpdate: true, updateAvailable: true),
              executeUpdate: () {
                executions++;
                return result.future;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(I18n.executeUpdate));
      await tester.pump();
      expect(executions, 1);
      final button = tester.widget<TextButton>(
        find.widgetWithText(TextButton, I18n.executeUpdate),
      );
      expect(button.onPressed, isNull);
      result.complete(UpdateInfoModel(state: 'waiting', reason: '游戏任务正在运行'));
      await tester.pumpAndSettle();
      expect(find.text('游戏任务正在运行'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'applied update survives restart outage then refreshes new version',
    (tester) async {
      var checks = 0;
      var polls = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: UpdaterView(
              loadInfo: () async => ++checks == 1
                  ? UpdateInfoModel(isUpdate: true, updateAvailable: true)
                  : UpdateInfoModel(
                      state: 'checked',
                      currentCommit: ['abc', 'author', 'time', 'new version'],
                    ),
              executeUpdate: () async => UpdateInfoModel(
                updated: true,
                success: true,
                restartRequired: true,
              ),
              loadStatus: () async => ++polls == 1
                  ? UpdateInfoModel(state: 'error', error: 'restarting')
                  : UpdateInfoModel(state: 'idle'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(I18n.executeUpdate));
      await tester.pumpAndSettle();
      expect(find.text('更新已应用，等待后端重启'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(find.text('更新已应用，等待后端重启'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(checks, 2);
      expect(find.text('new version'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
