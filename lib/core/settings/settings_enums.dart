/// The app's persisted settings vocabulary: value types and their defaults.
///
/// These live in core — not under `features/settings` — because they are
/// app-wide concerns: `core/widgets/person_avatar.dart` needs
/// [PersonPhotoFitMode], and every feature reads at least one of these values.
/// The providers that persist them stay in `features/settings` and re-export
/// this file, so existing imports keep resolving.
enum AppLandingView { tree, fan }

enum DateDisplayFormat { fullDate, monthYear, yearOnly }

enum RelationshipLabelStyle { gendered, neutral }

enum TreeCardSpacing { compact, normal, spacious }

enum TreeCardDensity { compact, normal, spacious }

enum PersonPhotoFitMode { cover, contain }

enum TreeLineThickness { thin, normal, thick }

enum TreeConnectorPalette { classic, forest, ocean, sunset }

enum AppThemeMode { system, light, dark }

enum BackupFrequency { daily, weekly, monthly }

const appLandingViewDefault = AppLandingView.tree;
const dateDisplayFormatDefault = DateDisplayFormat.fullDate;
const relationshipLabelStyleDefault = RelationshipLabelStyle.gendered;
const treeCardSpacingDefault = TreeCardSpacing.normal;
const treeCardDensityDefault = TreeCardDensity.normal;
const personPhotoFitModeDefault = PersonPhotoFitMode.cover;
const treeLineThicknessDefault = TreeLineThickness.normal;
const treeConnectorPaletteDefault = TreeConnectorPalette.classic;
const treeSpouseConnectorPaletteDefault = TreeConnectorPalette.classic;
const treeChildConnectorPaletteDefault = TreeConnectorPalette.classic;
const rememberLastRootPersonDefault = true;
const zoomOnLoadDefault = true;
const hideYearsForLivingDefault = false;
const appThemeModeDefault = AppThemeMode.system;
const backupAutoEnabledDefault = false;
const backupFrequencyDefault = BackupFrequency.weekly;
const backupWifiOnlyDefault = true;
const backupEncryptDefault = true;
