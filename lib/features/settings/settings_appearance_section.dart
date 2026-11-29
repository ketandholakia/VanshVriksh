import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/extensions/genealogy_person_extensions.dart';
import '../people/people_providers.dart';
import 'app_settings_provider.dart';
import 'fan_chart_settings_provider.dart';
import 'settings_cards.dart';

/// The "Appearance" group: theme, navigation defaults and every display
/// setting the tree and fan chart read.
///
/// Each provider is watched here rather than in the page shell, so changing
/// one setting rebuilds this section only.
class SettingsAppearanceSection extends ConsumerWidget {
  const SettingsAppearanceSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeModeAsync = ref.watch(appThemeModeProvider);
    final landingViewAsync = ref.watch(appLandingViewProvider);
    final rememberRootAsync = ref.watch(rememberLastRootPersonProvider);
    final defaultRootAsync = ref.watch(defaultRootPersonIdProvider);
    final peopleAsync = ref.watch(peopleListProvider);
    final zoomOnLoadAsync = ref.watch(zoomOnLoadProvider);
    final spacingAsync = ref.watch(treeCardSpacingProvider);
    final connectorPaletteAsync = ref.watch(treeConnectorPaletteProvider);
    final spousePaletteAsync = ref.watch(treeSpouseConnectorPaletteProvider);
    final childPaletteAsync = ref.watch(treeChildConnectorPaletteProvider);
    final lineThicknessAsync = ref.watch(treeLineThicknessProvider);
    final photoFitAsync = ref.watch(personPhotoFitModeProvider);
    final densityAsync = ref.watch(treeCardDensityProvider);
    final hideYearsAsync = ref.watch(hideYearsForLivingProvider);
    final dateFormatAsync = ref.watch(dateDisplayFormatProvider);
    final labelStyleAsync = ref.watch(relationshipLabelStyleProvider);
    final fanDepthAsync = ref.watch(fanChartAncestorGenerationsProvider);
    final fanDepth = fanDepthAsync.value ?? fanChartAncestorGenerationsDefault;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Appearance',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        SettingsDropdownCard<AppThemeMode>(
          icon: Icons.brightness_auto_outlined,
          title: 'Theme Mode',
          description: 'Choose how the app should match your device theme.',
          labelText: 'App theme',
          prefixIcon: Icons.palette_outlined,
          value: themeModeAsync.value ?? appThemeModeDefault,
          loading: themeModeAsync.isLoading,
          items: const [
            DropdownMenuItem(value: AppThemeMode.system, child: Text('System')),
            DropdownMenuItem(value: AppThemeMode.light, child: Text('Light')),
            DropdownMenuItem(value: AppThemeMode.dark, child: Text('Dark')),
          ],
          onChanged: (value) {
            if (value == null) return;
            ref.read(appThemeModeProvider.notifier).set(value);
          },
        ),
        const SizedBox(height: 8),
        SettingsDropdownCard<AppLandingView>(
          icon: Icons.route_outlined,
          title: 'Default Tree View',
          description: 'Used when you tap Tree in the bottom navigation.',
          labelText: 'Tree button opens',
          prefixIcon: Icons.switch_left_outlined,
          value: landingViewAsync.value ?? appLandingViewDefault,
          loading: landingViewAsync.isLoading,
          items: const [
            DropdownMenuItem(value: AppLandingView.tree, child: Text('Tree')),
            DropdownMenuItem(
              value: AppLandingView.fan,
              child: Text('Fan Chart'),
            ),
          ],
          onChanged: (value) {
            if (value == null) return;
            ref.read(appLandingViewProvider.notifier).set(value);
          },
        ),
        const SizedBox(height: 8),
        SettingsSwitchCard(
          icon: Icons.person_pin_outlined,
          title: 'Remember Last Root Person',
          subtitle:
              'Reopen Tree and Fan Chart from the last person you selected.',
          value: rememberRootAsync.value ?? rememberLastRootPersonDefault,
          loading: rememberRootAsync.isLoading,
          onChanged: (value) =>
              ref.read(rememberLastRootPersonProvider.notifier).set(value),
        ),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.person_pin_circle_outlined),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Default Root Person',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  'Used if no remembered root exists when opening Tree or Fan Chart.',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                peopleAsync.when(
                  loading: () => const LinearProgressIndicator(),
                  error: (error, stackTrace) => Text(
                    'Unable to load people for default root selection: $error',
                  ),
                  data: (people) {
                    return DropdownButtonFormField<String?>(
                      initialValue: defaultRootAsync.value,
                      decoration: const InputDecoration(
                        labelText: 'Default root person',
                        prefixIcon: Icon(Icons.account_tree_outlined),
                      ),
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('No default'),
                        ),
                        ...people.map(
                          (person) => DropdownMenuItem<String?>(
                            value: person.id,
                            child: Text(person.fullName),
                          ),
                        ),
                      ],
                      onChanged: defaultRootAsync.isLoading
                          ? null
                          : (value) => ref
                                .read(defaultRootPersonIdProvider.notifier)
                                .set(value),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        SettingsSwitchCard(
          icon: Icons.zoom_out_map_outlined,
          title: 'Zoom / Fit On Load',
          subtitle: 'Fit Tree and Fan Chart to the screen when they open.',
          value: zoomOnLoadAsync.value ?? zoomOnLoadDefault,
          loading: zoomOnLoadAsync.isLoading,
          onChanged: (value) =>
              ref.read(zoomOnLoadProvider.notifier).set(value),
        ),
        const SizedBox(height: 8),
        SettingsDropdownCard<TreeCardSpacing>(
          icon: Icons.space_dashboard_outlined,
          title: 'Tree / Fan Card Spacing',
          description:
              'Controls how spread out the relationship cards are in Tree and Fan Chart.',
          labelText: 'Spacing',
          prefixIcon: Icons.tune_outlined,
          value: spacingAsync.value ?? treeCardSpacingDefault,
          loading: spacingAsync.isLoading,
          items: const [
            DropdownMenuItem(
              value: TreeCardSpacing.compact,
              child: Text('Compact'),
            ),
            DropdownMenuItem(
              value: TreeCardSpacing.normal,
              child: Text('Normal'),
            ),
            DropdownMenuItem(
              value: TreeCardSpacing.spacious,
              child: Text('Spacious'),
            ),
          ],
          onChanged: (value) {
            if (value == null) return;
            ref.read(treeCardSpacingProvider.notifier).set(value);
          },
        ),
        const SizedBox(height: 8),
        _ConnectorColorsCard(
          connectorPaletteAsync: connectorPaletteAsync,
          spousePaletteAsync: spousePaletteAsync,
          childPaletteAsync: childPaletteAsync,
        ),
        const SizedBox(height: 8),
        SettingsDropdownCard<TreeLineThickness>(
          icon: Icons.straighten_outlined,
          title: 'Tree Line Thickness',
          description:
              'Controls how bold the connector lines appear in Tree and Fan Chart.',
          labelText: 'Line thickness',
          prefixIcon: Icons.line_weight_outlined,
          value: lineThicknessAsync.value ?? treeLineThicknessDefault,
          loading: lineThicknessAsync.isLoading,
          items: const [
            DropdownMenuItem(
              value: TreeLineThickness.thin,
              child: Text('Thin'),
            ),
            DropdownMenuItem(
              value: TreeLineThickness.normal,
              child: Text('Normal'),
            ),
            DropdownMenuItem(
              value: TreeLineThickness.thick,
              child: Text('Thick'),
            ),
          ],
          onChanged: (value) {
            if (value == null) return;
            ref.read(treeLineThicknessProvider.notifier).set(value);
          },
        ),
        const SizedBox(height: 8),
        SettingsDropdownCard<PersonPhotoFitMode>(
          icon: Icons.crop_free_outlined,
          title: 'Photo Crop Mode',
          description:
              'Choose how profile photos are drawn inside circular avatars.',
          labelText: 'Photo mode',
          prefixIcon: Icons.photo_size_select_actual_outlined,
          value: photoFitAsync.value ?? personPhotoFitModeDefault,
          loading: photoFitAsync.isLoading,
          items: const [
            DropdownMenuItem(
              value: PersonPhotoFitMode.cover,
              child: Text('Crop to fill'),
            ),
            DropdownMenuItem(
              value: PersonPhotoFitMode.contain,
              child: Text('Fit inside'),
            ),
          ],
          onChanged: (value) {
            if (value == null) return;
            ref.read(personPhotoFitModeProvider.notifier).set(value);
          },
        ),
        const SizedBox(height: 8),
        SettingsDropdownCard<TreeCardDensity>(
          icon: Icons.view_comfy_outlined,
          title: 'Tree / Fan Card Density',
          description:
              'Changes card size and font density in Tree and Fan Chart.',
          labelText: 'Card density',
          prefixIcon: Icons.dashboard_customize_outlined,
          value: densityAsync.value ?? treeCardDensityDefault,
          loading: densityAsync.isLoading,
          items: const [
            DropdownMenuItem(
              value: TreeCardDensity.compact,
              child: Text('Compact'),
            ),
            DropdownMenuItem(
              value: TreeCardDensity.normal,
              child: Text('Normal'),
            ),
            DropdownMenuItem(
              value: TreeCardDensity.spacious,
              child: Text('Spacious'),
            ),
          ],
          onChanged: (value) {
            if (value == null) return;
            ref.read(treeCardDensityProvider.notifier).set(value);
          },
        ),
        const SizedBox(height: 8),
        SettingsSwitchCard(
          icon: Icons.visibility_off_outlined,
          title: 'Hide Years for Living People',
          subtitle:
              'Show living people without year details in dates and tree cards.',
          value: hideYearsAsync.value ?? hideYearsForLivingDefault,
          loading: hideYearsAsync.isLoading,
          onChanged: (value) =>
              ref.read(hideYearsForLivingProvider.notifier).set(value),
        ),
        const SizedBox(height: 8),
        SettingsDropdownCard<DateDisplayFormat>(
          icon: Icons.calendar_month_outlined,
          title: 'Date Format',
          description: 'Applied across profile, people list, and tree cards.',
          labelText: 'Display format',
          prefixIcon: Icons.date_range_outlined,
          value: dateFormatAsync.value ?? dateDisplayFormatDefault,
          loading: dateFormatAsync.isLoading,
          items: const [
            DropdownMenuItem(
              value: DateDisplayFormat.fullDate,
              child: Text('Full date (DD-MM-YYYY)'),
            ),
            DropdownMenuItem(
              value: DateDisplayFormat.monthYear,
              child: Text('Month + year'),
            ),
            DropdownMenuItem(
              value: DateDisplayFormat.yearOnly,
              child: Text('Year only'),
            ),
          ],
          onChanged: (value) {
            if (value == null) return;
            ref.read(dateDisplayFormatProvider.notifier).set(value);
          },
        ),
        const SizedBox(height: 8),
        SettingsDropdownCard<RelationshipLabelStyle>(
          icon: Icons.family_restroom_outlined,
          title: 'Relationship Labels',
          description:
              'Switch between gendered labels and neutral labels in the tree views.',
          labelText: 'Label style',
          prefixIcon: Icons.label_outline,
          value: labelStyleAsync.value ?? relationshipLabelStyleDefault,
          loading: labelStyleAsync.isLoading,
          items: const [
            DropdownMenuItem(
              value: RelationshipLabelStyle.gendered,
              child: Text('Gendered'),
            ),
            DropdownMenuItem(
              value: RelationshipLabelStyle.neutral,
              child: Text('Neutral'),
            ),
          ],
          onChanged: (value) {
            if (value == null) return;
            ref.read(relationshipLabelStyleProvider.notifier).set(value);
          },
        ),
        const SizedBox(height: 8),
        SettingsDropdownCard<int>(
          icon: Icons.pie_chart_outline,
          title: 'Fan Chart Depth',
          description: 'Generations shown: $fanDepth',
          labelText: 'Ancestry generations',
          prefixIcon: Icons.settings_input_component_outlined,
          value: fanDepth,
          loading: fanDepthAsync.isLoading,
          items: fanChartAncestorGenerationsOptions
              .map(
                (value) => DropdownMenuItem(
                  value: value,
                  child: Text(
                    value == 4 ? '4 generations' : '$value generations',
                  ),
                ),
              )
              .toList(),
          footer:
              'Higher values show more ancestors but can make the fan chart denser.',
          onChanged: (value) {
            if (value == null) return;
            ref.read(fanChartAncestorGenerationsProvider.notifier).set(value);
          },
        ),
      ],
    );
  }
}

/// The connector-colors card: one full-width dropdown plus the spouse and
/// child palettes side by side, as the original layout had them.
class _ConnectorColorsCard extends ConsumerWidget {
  const _ConnectorColorsCard({
    required this.connectorPaletteAsync,
    required this.spousePaletteAsync,
    required this.childPaletteAsync,
  });

  final AsyncValue<TreeConnectorPalette> connectorPaletteAsync;
  final AsyncValue<TreeConnectorPalette> spousePaletteAsync;
  final AsyncValue<TreeConnectorPalette> childPaletteAsync;

  static const _paletteItems = [
    DropdownMenuItem(
      value: TreeConnectorPalette.classic,
      child: Text('Classic'),
    ),
    DropdownMenuItem(value: TreeConnectorPalette.forest, child: Text('Forest')),
    DropdownMenuItem(value: TreeConnectorPalette.ocean, child: Text('Ocean')),
    DropdownMenuItem(value: TreeConnectorPalette.sunset, child: Text('Sunset')),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.palette_outlined),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Connector Colors',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Customize branch, spouse, and child accents in the genealogy tree.',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<TreeConnectorPalette>(
              initialValue:
                  connectorPaletteAsync.value ?? treeConnectorPaletteDefault,
              decoration: const InputDecoration(
                labelText: 'Branch palette',
                prefixIcon: Icon(Icons.account_tree_outlined),
              ),
              items: _paletteItems,
              onChanged: connectorPaletteAsync.isLoading
                  ? null
                  : (value) {
                      if (value == null) return;
                      ref
                          .read(treeConnectorPaletteProvider.notifier)
                          .set(value);
                    },
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<TreeConnectorPalette>(
                    initialValue:
                        spousePaletteAsync.value ??
                        treeSpouseConnectorPaletteDefault,
                    decoration: const InputDecoration(
                      labelText: 'Spouse palette',
                      prefixIcon: Icon(Icons.favorite_border),
                    ),
                    items: _paletteItems,
                    onChanged: spousePaletteAsync.isLoading
                        ? null
                        : (value) {
                            if (value == null) return;
                            ref
                                .read(
                                  treeSpouseConnectorPaletteProvider.notifier,
                                )
                                .set(value);
                          },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<TreeConnectorPalette>(
                    initialValue:
                        childPaletteAsync.value ??
                        treeChildConnectorPaletteDefault,
                    decoration: const InputDecoration(
                      labelText: 'Child palette',
                      prefixIcon: Icon(Icons.child_care),
                    ),
                    items: _paletteItems,
                    onChanged: childPaletteAsync.isLoading
                        ? null
                        : (value) {
                            if (value == null) return;
                            ref
                                .read(
                                  treeChildConnectorPaletteProvider.notifier,
                                )
                                .set(value);
                          },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
