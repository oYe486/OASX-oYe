import 'package:flutter_test/flutter_test.dart';
import 'package:oasx/modules/args/settings_layout.dart';
import 'package:oasx/translation/i18n.dart';

// Names from ConfigModel().script_task, independent of the display layout.
const _groups = {
  'Script': {
    'device':
        'serial handle package_name screenshot_method control_method adb_restart emulatorinfo_type emulatorinfo_name emulatorinfo_path emulator_window_minimize run_background_only low_spec_mode continuous_task_rest_enable continuous_task_rest_interval resource_precache_enable',
    'error':
        'handle_error error_repeated save_error screenshot_length notify_enable notify_config',
    'optimization':
        'startup_task_shuffle_enable screenshot_interval combat_screenshot_interval task_hoarding_duration idle_close_emulator_enable schedule_rule',
    'anti_ban':
        'enable sleep_start sleep_end daily_active_limit daily_runtime_limit long_rest_duration click_timing_enable settlement_burst_enable',
  },
  'Restart': {
    'restart_config': 'error_restart error_restart_limit',
    'login_character_config': 'character',
  },
  'GlobalGame': {
    'emergency': 'friend_invitation',
    'costume_config':
        'costume_team_type costume_shikigami_type costume_main_type costume_battle_type costume_realm_type costume_sign_type',
    'battle': 'battle_timeout on_takeover',
    'ocr': 'save_ocr_log',
    'team_flow': 'enable broker port transport ca username password',
  },
};

void main() {
  test('Each server field appears once and only on its intended page', () {
    final payloads = {
      for (final task in _groups.entries)
        task.key: {
          for (final group in task.value.entries)
            group.key: [
              for (final name in group.value.split(' ')) {'name': name},
            ],
        },
    };
    final seen = <(SettingSource, String)>{};
    final totals = <String, int>{};
    for (final page in SettingsLayout.pages.keys) {
      final sections = SettingsLayout.project(page, {
        for (final task in SettingsLayout.sources(page)) task: payloads[task]!,
      });
      expect(sections.keys, SettingsLayout.pages[page]!.keys);
      for (final field in sections.values.expand((fields) => fields)) {
        expect(seen.add((field.source, field.data['name'] as String)), isTrue);
        totals[page] = (totals[page] ?? 0) + 1;
      }
    }
    expect(totals, {
      'settings_device': 10,
      'settings_capture': 8,
      'settings_schedule': 12,
      'settings_recovery': 9,
      'settings_battle': 10,
      'settings_costume': 6,
    });
    expect(seen, hasLength(55));
    for (final locale in Messages().keys.values) {
      for (final page in SettingsLayout.pages.entries) {
        expect(locale[page.key], isNotEmpty);
        for (final section in page.value.keys) {
          expect(locale[section], isNotEmpty);
        }
      }
    }
  });

  test('New fields remain accessible and partial menus stay compatible', () {
    const partial = ['Restart', 'GlobalGame'];
    expect(SettingsLayout.catalog('Config', partial), partial);
    expect(SettingsLayout.catalog('Other', ['Script']), ['Script']);
    expect(SettingsLayout.catalog('Config', [..._groups.keys, 'Other']), [
      ...SettingsLayout.pages.keys,
      'Other',
    ]);
    final payload = {
      'Script': {
        'device': [
          {'name': 'new_option'},
          {'name': 'low_spec_mode'},
        ],
      },
    };
    final device = SettingsLayout.project('settings_device', payload);
    expect(device.keys, ['device']);
    expect(device['device']!.single.data['name'], 'new_option');
    final capture = SettingsLayout.project('settings_capture', payload);
    expect(
      capture['settings_performance']!.single.data['name'],
      'low_spec_mode',
    );
  });
}
