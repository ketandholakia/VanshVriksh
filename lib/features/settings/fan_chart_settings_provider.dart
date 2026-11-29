import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'settings_entry.dart';

const int fanChartAncestorGenerationsDefault = 6;
const List<int> fanChartAncestorGenerationsOptions = [4, 5, 6, 7, 8];

const _fanChartAncestorGenerationsKey = 'fan_chart_ancestor_generations';

class FanChartAncestorGenerationsController extends IntSettingsEntry {
  FanChartAncestorGenerationsController()
    : super(
        key: _fanChartAncestorGenerationsKey,
        fallback: fanChartAncestorGenerationsDefault,
      );
}

final fanChartAncestorGenerationsProvider =
    AsyncNotifierProvider<FanChartAncestorGenerationsController, int>(
      FanChartAncestorGenerationsController.new,
    );
