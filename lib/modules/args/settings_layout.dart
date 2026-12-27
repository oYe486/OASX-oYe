import 'package:get/get.dart';
import 'package:oasx/api/api_client.dart';
import 'package:oasx/translation/i18n_content.dart';

typedef SettingSource = (String, String);
typedef SettingField = ({SettingSource source, Map<String, dynamic> data});

/// Display sections only. The API and saved JSON still use the original paths.
abstract final class SettingsLayout {
  static const _device = (I18n.script, 'device');
  static const _performance = (I18n.script, 'optimization');
  static const _activity = (I18n.script, 'anti_ban');
  static const _error = (I18n.script, 'error');
  static const _skins = (I18n.globalGame, 'costume_config');

  static const pages = <String, Map<String, Map<SettingSource, List<String>>>>{
    'settings_device': {
      'settings_connection': {
        _device: ['serial', 'handle', 'adb_restart'],
      },
      'settings_emulator_start': {
        _device: [
          'emulatorinfo_type',
          'emulatorinfo_name',
          'emulatorinfo_path',
          'emulator_window_minimize',
          'run_background_only',
        ],
      },
      'settings_login': {
        _device: ['package_name'],
        (I18n.restart, 'login_character_config'): ['character'],
      },
    },
    'settings_capture': {
      'settings_screenshots': {
        _device: ['screenshot_method'],
        _performance: ['screenshot_interval', 'combat_screenshot_interval'],
      },
      'settings_controls': {
        _device: ['control_method'],
        _activity: ['click_timing_enable', 'settlement_burst_enable'],
      },
      'settings_performance': {
        _device: ['low_spec_mode', 'resource_precache_enable'],
      },
    },
    'settings_schedule': {
      'settings_queue': {
        _performance: [
          'schedule_rule',
          'startup_task_shuffle_enable',
          'task_hoarding_duration',
          'idle_close_emulator_enable',
        ],
      },
      'settings_rest': {
        _device: [
          'continuous_task_rest_enable',
          'continuous_task_rest_interval',
        ],
      },
      'settings_limits': {
        _activity: [
          'enable',
          'sleep_start',
          'sleep_end',
          'daily_runtime_limit',
          'daily_active_limit',
          'long_rest_duration',
        ],
      },
    },
    'settings_recovery': {
      'settings_errors': {
        _error: ['handle_error', 'error_repeated'],
        (I18n.restart, 'restart_config'): [
          'error_restart',
          'error_restart_limit',
        ],
      },
      'settings_logging': {
        _error: ['save_error', 'screenshot_length'],
        (I18n.globalGame, 'ocr'): ['save_ocr_log'],
      },
      'settings_notifications': {
        _error: ['notify_enable', 'notify_config'],
      },
    },
    'settings_battle': {
      'settings_takeover': {
        (I18n.globalGame, 'battle'): ['on_takeover', 'battle_timeout'],
      },
      'settings_invitations': {
        (I18n.globalGame, 'emergency'): ['friend_invitation'],
      },
      'settings_team': {
        (I18n.globalGame, 'team_flow'): [
          'enable',
          'broker',
          'port',
          'transport',
          'ca',
          'username',
          'password',
        ],
      },
    },
    'settings_costume': {
      'settings_scenes': {
        _skins: ['costume_team_type', 'costume_shikigami_type'],
      },
      'settings_adapted': {
        _skins: [
          'costume_main_type',
          'costume_realm_type',
          'costume_sign_type',
          'costume_battle_type',
        ],
      },
    },
  };

  // Each origin owns one fallback page for future fields from newer servers.
  static const originals = {
    I18n.script: 'settings_device',
    I18n.restart: 'settings_recovery',
    I18n.globalGame: 'settings_battle',
  };

  static final _known = {
    for (final page in pages.values)
      for (final section in page.values)
        for (final entry in section.entries)
          for (final name in entry.value) (entry.key, name),
  };

  static Set<String> sources(String page) => {
    for (final section in pages[page]!.values)
      for (final source in section.keys) source.$1,
  };

  static List<String> catalog(String group, List<String> tasks) {
    if (group != 'Config' || !tasks.toSet().containsAll(originals.keys)) {
      return tasks;
    }
    return [
      for (final task in tasks)
        if (task == I18n.script)
          ...pages.keys
        else if (!originals.containsKey(task))
          task,
    ];
  }

  // Scoped labels take precedence over ambiguous global translations.
  static const labels = {
    ('device', 'handle'): 'settings_handle',
    ('device', 'emulatorinfo_name'): 'settings_instance',
    ('login_character_config', 'character'): 'settings_character',
    ('error', 'error_repeated'): 'settings_repeated',
    ('anti_ban', 'enable'): 'settings_enable_limits',
    ('team_flow', 'enable'): 'settings_enable_team',
  };

  static bool matches(String page, String query) {
    final sections = pages[page];
    if (sections == null) return false;
    bool match(String key) =>
        key.toLowerCase().contains(query) ||
        key.tr.toLowerCase().contains(query);
    for (final section in sections.entries) {
      if (match(section.key)) return true;
      for (final entry in section.value.entries) {
        final (task, group) = entry.key;
        if (match(task) || match(group)) return true;
        for (final name in entry.value) {
          if (match(name) || match(labels[(group, name)] ?? name)) return true;
        }
      }
    }
    return false;
  }

  static Future<Map<String, Map<String, dynamic>>> _fetch(
    String config,
    String page,
  ) async {
    final tasks = sources(page);
    final payloads = await Future.wait(
      tasks.map((task) async {
        final groups = await ApiClient().getScriptTask(config, task);
        if (groups.isEmpty) throw 'settings_load_error'.tr;
        return MapEntry(task, groups);
      }),
    );
    return Map.fromEntries(payloads);
  }

  static Future<Map<String, List<SettingField>>> load(
    String config,
    String page,
  ) async {
    final sections = project(page, await _fetch(config, page));
    if (sections.isEmpty) throw 'settings_load_error'.tr;
    return sections;
  }

  /// A displayed section may only cover part of a stored group. Copy whole
  /// groups server-side when possible (in particular, team credentials).
  static Future<bool> copy({
    required String from,
    required String to,
    required String page,
    String? section,
  }) async {
    final payloads = await _fetch(from, page);
    final sections = project(page, payloads);
    final selected = <SettingSource, List<Map<String, dynamic>>>{};
    for (final entry in sections.entries) {
      if (section != null && entry.key != section) continue;
      for (final field in entry.value) {
        (selected[field.source] ??= []).add(field.data);
      }
    }
    final api = ApiClient();
    for (final entry in selected.entries) {
      final (task, group) = entry.key;
      if (entry.value.length == payloads[task]![group].length) {
        if (!await api.copyGroup(task, group, to, from)) return false;
      } else {
        for (final item in entry.value) {
          if (!await api.putScriptArg(
            to,
            task,
            group,
            item['name'],
            item['type'],
            item['value'],
          )) {
            return false;
          }
        }
      }
    }
    return selected.isNotEmpty;
  }

  static Map<String, List<SettingField>> project(
    String page,
    Map<String, Map<String, dynamic>> payloads,
  ) {
    final fields = <(SettingSource, String), SettingField>{};
    for (final task in payloads.entries) {
      for (final group in task.value.entries) {
        final source = (task.key, group.key);
        for (final item in group.value as List) {
          fields[(source, item['name'] as String)] = (
            source: source,
            data: item as Map<String, dynamic>,
          );
        }
      }
    }
    final result = <String, List<SettingField>>{};
    for (final section in pages[page]!.entries) {
      final members = [
        for (final entry in section.value.entries)
          for (final name in entry.value)
            if (fields[(entry.key, name)] case final field?) field,
      ];
      if (members.isNotEmpty) result[section.key] = members;
    }
    for (final entry in fields.entries) {
      final field = entry.value;
      if (originals[field.source.$1] == page && !_known.contains(entry.key)) {
        (result[field.source.$2] ??= []).add(field);
      }
    }
    return result;
  }
}
