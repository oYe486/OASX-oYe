part of args;

enum WantedCooperationReward {
  gold(1, 'wanted_cooperation_gold'),
  food(4, 'wanted_cooperation_food'),
  sushi(8, 'wanted_cooperation_sushi'),
  jade(2, 'wanted_cooperation_jade');

  const WantedCooperationReward(this.bit, this.label);

  final int bit;
  final String label;
}

/// Keep the backend's existing enum contract while editing individual rewards.
class WantedCooperationSelection {
  static const values = <String>[
    'NoInvite',
    'GoldOnly',
    'JadeOnly',
    'GoldAndJade',
    'FoodOnly',
    'GoldAndFood',
    'JadeAndFood',
    'GoldAndJadeAndFood',
    'SushiOnly',
    'GoldAndSushi',
    'JadeAndSushi',
    'GoldAndJadeAndSushi',
    'FoodAndSushi',
    'GoldAndFoodAndSushi',
    'JadeAndFoodAndSushi',
    'Any',
  ];

  static bool supports(String group, ArgumentModel model) {
    return group == 'wanted_quests_config' &&
        model.title == 'cooperation_type' &&
        model.type == 'enum' &&
        values.contains(model.value) &&
        values.every((value) => model.enumEnum?.contains(value) ?? false);
  }

  static bool contains(String value, WantedCooperationReward reward) {
    final mask = values.indexOf(value);
    return mask >= 0 && (mask & reward.bit) != 0;
  }

  static String toggle(
    String value,
    WantedCooperationReward reward,
    bool selected,
  ) {
    final mask = values.indexOf(value);
    if (mask < 0) throw ArgumentError.value(value, 'value');
    return values[selected ? mask | reward.bit : mask & ~reward.bit];
  }
}
