import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/settings/settings_enums.dart';

export '../../core/settings/settings_enums.dart';
import 'settings_entry.dart';

// The persisted key strings below are load-bearing wire format: they must
// stay stable across releases or users' settings reset. The wire formats for
// the enum values are pinned by test/features/settings/settings_entry_test.dart.
const _appLandingViewKey = 'app_landing_view';
const _dateDisplayFormatKey = 'date_display_format';
const _relationshipLabelStyleKey = 'relationship_label_style';
const _treeCardSpacingKey = 'tree_card_spacing';
const _treeCardDensityKey = 'tree_card_density';
const _personPhotoFitModeKey = 'person_photo_fit_mode';
const _treeLineThicknessKey = 'tree_line_thickness';
const _treeConnectorPaletteKey = 'tree_connector_palette';
const _treeSpouseConnectorPaletteKey = 'tree_spouse_connector_palette';
const _treeChildConnectorPaletteKey = 'tree_child_connector_palette';
const _zoomOnLoadKey = 'zoom_on_load';
const _rememberLastRootPersonKey = 'remember_last_root_person';
const _lastRootPersonIdKey = 'last_root_person_id';
const _defaultRootPersonIdKey = 'default_root_person_id';
const _hideYearsForLivingKey = 'hide_years_for_living';
const _appThemeModeKey = 'app_theme_mode';
const _backupAutoEnabledKey = 'backup_auto_enabled';
const _backupFrequencyKey = 'backup_frequency';
const _backupWifiOnlyKey = 'backup_wifi_only';
const _backupEncryptKey = 'backup_encrypt';

class AppLandingViewController extends EnumSettingsEntry<AppLandingView> {
  AppLandingViewController()
    : super(
        key: _appLandingViewKey,
        fallback: appLandingViewDefault,
        valuesByWire: const {
          'tree': AppLandingView.tree,
          'fan': AppLandingView.fan,
        },
      );
}

class DateDisplayFormatController extends EnumSettingsEntry<DateDisplayFormat> {
  DateDisplayFormatController()
    : super(
        key: _dateDisplayFormatKey,
        fallback: dateDisplayFormatDefault,
        valuesByWire: const {
          'full_date': DateDisplayFormat.fullDate,
          'month_year': DateDisplayFormat.monthYear,
          'year_only': DateDisplayFormat.yearOnly,
        },
      );
}

class RelationshipLabelStyleController
    extends EnumSettingsEntry<RelationshipLabelStyle> {
  RelationshipLabelStyleController()
    : super(
        key: _relationshipLabelStyleKey,
        fallback: relationshipLabelStyleDefault,
        valuesByWire: const {
          'gendered': RelationshipLabelStyle.gendered,
          'neutral': RelationshipLabelStyle.neutral,
        },
      );
}

class TreeCardSpacingController extends EnumSettingsEntry<TreeCardSpacing> {
  TreeCardSpacingController()
    : super(
        key: _treeCardSpacingKey,
        fallback: treeCardSpacingDefault,
        valuesByWire: const {
          'compact': TreeCardSpacing.compact,
          'normal': TreeCardSpacing.normal,
          'spacious': TreeCardSpacing.spacious,
        },
      );
}

class TreeCardDensityController extends EnumSettingsEntry<TreeCardDensity> {
  TreeCardDensityController()
    : super(
        key: _treeCardDensityKey,
        fallback: treeCardDensityDefault,
        valuesByWire: const {
          'compact': TreeCardDensity.compact,
          'normal': TreeCardDensity.normal,
          'spacious': TreeCardDensity.spacious,
        },
      );
}

class PersonPhotoFitModeController
    extends EnumSettingsEntry<PersonPhotoFitMode> {
  PersonPhotoFitModeController()
    : super(
        key: _personPhotoFitModeKey,
        fallback: personPhotoFitModeDefault,
        valuesByWire: const {
          'cover': PersonPhotoFitMode.cover,
          'contain': PersonPhotoFitMode.contain,
        },
      );
}

class TreeLineThicknessController extends EnumSettingsEntry<TreeLineThickness> {
  TreeLineThicknessController()
    : super(
        key: _treeLineThicknessKey,
        fallback: treeLineThicknessDefault,
        valuesByWire: const {
          'thin': TreeLineThickness.thin,
          'normal': TreeLineThickness.normal,
          'thick': TreeLineThickness.thick,
        },
      );
}

class TreeConnectorPaletteController
    extends EnumSettingsEntry<TreeConnectorPalette> {
  TreeConnectorPaletteController()
    : super(
        key: _treeConnectorPaletteKey,
        fallback: treeConnectorPaletteDefault,
        valuesByWire: const {
          'classic': TreeConnectorPalette.classic,
          'forest': TreeConnectorPalette.forest,
          'ocean': TreeConnectorPalette.ocean,
          'sunset': TreeConnectorPalette.sunset,
        },
      );
}

class TreeSpouseConnectorPaletteController
    extends EnumSettingsEntry<TreeConnectorPalette> {
  TreeSpouseConnectorPaletteController()
    : super(
        key: _treeSpouseConnectorPaletteKey,
        fallback: treeSpouseConnectorPaletteDefault,
        valuesByWire: const {
          'classic': TreeConnectorPalette.classic,
          'forest': TreeConnectorPalette.forest,
          'ocean': TreeConnectorPalette.ocean,
          'sunset': TreeConnectorPalette.sunset,
        },
      );
}

class TreeChildConnectorPaletteController
    extends EnumSettingsEntry<TreeConnectorPalette> {
  TreeChildConnectorPaletteController()
    : super(
        key: _treeChildConnectorPaletteKey,
        fallback: treeChildConnectorPaletteDefault,
        valuesByWire: const {
          'classic': TreeConnectorPalette.classic,
          'forest': TreeConnectorPalette.forest,
          'ocean': TreeConnectorPalette.ocean,
          'sunset': TreeConnectorPalette.sunset,
        },
      );
}

class AppThemeModeController extends EnumSettingsEntry<AppThemeMode> {
  AppThemeModeController()
    : super(
        key: _appThemeModeKey,
        fallback: appThemeModeDefault,
        valuesByWire: const {
          'system': AppThemeMode.system,
          'light': AppThemeMode.light,
          'dark': AppThemeMode.dark,
        },
      );
}

class BackupFrequencyController extends EnumSettingsEntry<BackupFrequency> {
  BackupFrequencyController()
    : super(
        key: _backupFrequencyKey,
        fallback: backupFrequencyDefault,
        valuesByWire: const {
          'daily': BackupFrequency.daily,
          'weekly': BackupFrequency.weekly,
          'monthly': BackupFrequency.monthly,
        },
      );
}

class ZoomOnLoadController extends BoolSettingsEntry {
  ZoomOnLoadController()
    : super(key: _zoomOnLoadKey, fallback: zoomOnLoadDefault);
}

class HideYearsForLivingController extends BoolSettingsEntry {
  HideYearsForLivingController()
    : super(key: _hideYearsForLivingKey, fallback: hideYearsForLivingDefault);
}

class BackupAutoEnabledController extends BoolSettingsEntry {
  BackupAutoEnabledController()
    : super(key: _backupAutoEnabledKey, fallback: backupAutoEnabledDefault);
}

class BackupWifiOnlyController extends BoolSettingsEntry {
  BackupWifiOnlyController()
    : super(key: _backupWifiOnlyKey, fallback: backupWifiOnlyDefault);
}

class BackupEncryptController extends BoolSettingsEntry {
  BackupEncryptController()
    : super(key: _backupEncryptKey, fallback: backupEncryptDefault);
}

/// Remembering the last root person also clears it when disabled, so the
/// stale id cannot resurface the next time the setting is switched on.
class RememberLastRootPersonController extends BoolSettingsEntry {
  RememberLastRootPersonController()
    : super(
        key: _rememberLastRootPersonKey,
        fallback: rememberLastRootPersonDefault,
      );

  @override
  Future<void> write(SharedPreferences prefs, bool value) async {
    await prefs.setBool(key, value);
    if (!value) {
      await prefs.remove(_lastRootPersonIdKey);
    }
  }
}

class LastRootPersonIdController extends OptionalStringSettingsEntry {
  LastRootPersonIdController()
    : super(key: _lastRootPersonIdKey, fallback: null);
}

class DefaultRootPersonIdController extends OptionalStringSettingsEntry {
  DefaultRootPersonIdController()
    : super(key: _defaultRootPersonIdKey, fallback: null);
}

final appLandingViewProvider =
    AsyncNotifierProvider<AppLandingViewController, AppLandingView>(
      AppLandingViewController.new,
    );

final dateDisplayFormatProvider =
    AsyncNotifierProvider<DateDisplayFormatController, DateDisplayFormat>(
      DateDisplayFormatController.new,
    );

final relationshipLabelStyleProvider =
    AsyncNotifierProvider<
      RelationshipLabelStyleController,
      RelationshipLabelStyle
    >(RelationshipLabelStyleController.new);

final treeCardSpacingProvider =
    AsyncNotifierProvider<TreeCardSpacingController, TreeCardSpacing>(
      TreeCardSpacingController.new,
    );

final treeCardDensityProvider =
    AsyncNotifierProvider<TreeCardDensityController, TreeCardDensity>(
      TreeCardDensityController.new,
    );

final personPhotoFitModeProvider =
    AsyncNotifierProvider<PersonPhotoFitModeController, PersonPhotoFitMode>(
      PersonPhotoFitModeController.new,
    );

final treeLineThicknessProvider =
    AsyncNotifierProvider<TreeLineThicknessController, TreeLineThickness>(
      TreeLineThicknessController.new,
    );

final treeConnectorPaletteProvider =
    AsyncNotifierProvider<TreeConnectorPaletteController, TreeConnectorPalette>(
      TreeConnectorPaletteController.new,
    );

final treeSpouseConnectorPaletteProvider =
    AsyncNotifierProvider<
      TreeSpouseConnectorPaletteController,
      TreeConnectorPalette
    >(TreeSpouseConnectorPaletteController.new);

final treeChildConnectorPaletteProvider =
    AsyncNotifierProvider<
      TreeChildConnectorPaletteController,
      TreeConnectorPalette
    >(TreeChildConnectorPaletteController.new);

final zoomOnLoadProvider = AsyncNotifierProvider<ZoomOnLoadController, bool>(
  ZoomOnLoadController.new,
);

final hideYearsForLivingProvider =
    AsyncNotifierProvider<HideYearsForLivingController, bool>(
      HideYearsForLivingController.new,
    );

final appThemeModeProvider =
    AsyncNotifierProvider<AppThemeModeController, AppThemeMode>(
      AppThemeModeController.new,
    );

final backupAutoEnabledProvider =
    AsyncNotifierProvider<BackupAutoEnabledController, bool>(
      BackupAutoEnabledController.new,
    );

final backupFrequencyProvider =
    AsyncNotifierProvider<BackupFrequencyController, BackupFrequency>(
      BackupFrequencyController.new,
    );

final backupWifiOnlyProvider =
    AsyncNotifierProvider<BackupWifiOnlyController, bool>(
      BackupWifiOnlyController.new,
    );

final backupEncryptProvider =
    AsyncNotifierProvider<BackupEncryptController, bool>(
      BackupEncryptController.new,
    );

final rememberLastRootPersonProvider =
    AsyncNotifierProvider<RememberLastRootPersonController, bool>(
      RememberLastRootPersonController.new,
    );

final lastRootPersonIdProvider =
    AsyncNotifierProvider<LastRootPersonIdController, String?>(
      LastRootPersonIdController.new,
    );

final defaultRootPersonIdProvider =
    AsyncNotifierProvider<DefaultRootPersonIdController, String?>(
      DefaultRootPersonIdController.new,
    );
