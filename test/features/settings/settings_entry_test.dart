// The settings persistence machinery.
//
// The most important property here is wire-format stability: the strings
// written to SharedPreferences must never change, or a release silently
// resets users' settings. Every enum value of every persisted setting is
// pinned to its historical string.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:vanshvriksh/features/settings/app_settings_provider.dart';
import 'package:vanshvriksh/features/settings/fan_chart_settings_provider.dart';
import 'package:vanshvriksh/features/settings/settings_entry.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  /// A fresh container over the real providers, disposed with the test.
  ProviderContainer makeContainer() {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    return container;
  }

  group('wire format stays stable', () {
    test('every enum value persists as its historical string', () async {
      final container = makeContainer();
      final prefs = await SharedPreferences.getInstance();

      Future<void> round<E extends Enum>(
        Future<void> Function(E) setValue,
        E value,
        String key,
        String wire,
      ) async {
        await setValue(value);
        expect(prefs.getString(key), wire, reason: '$value under $key');
      }

      // Landing view.
      await round(
        (v) => container.read(appLandingViewProvider.notifier).set(v),
        AppLandingView.tree,
        'app_landing_view',
        'tree',
      );
      await round(
        (v) => container.read(appLandingViewProvider.notifier).set(v),
        AppLandingView.fan,
        'app_landing_view',
        'fan',
      );

      // Date display format (historically snake_case, not enum names).
      Future<void> setFormat(DateDisplayFormat v) =>
          container.read(dateDisplayFormatProvider.notifier).set(v);
      await round(
        setFormat,
        DateDisplayFormat.fullDate,
        'date_display_format',
        'full_date',
      );
      await round(
        setFormat,
        DateDisplayFormat.monthYear,
        'date_display_format',
        'month_year',
      );
      await round(
        setFormat,
        DateDisplayFormat.yearOnly,
        'date_display_format',
        'year_only',
      );

      // Relationship label style.
      Future<void> setStyle(RelationshipLabelStyle v) =>
          container.read(relationshipLabelStyleProvider.notifier).set(v);
      await round(
        setStyle,
        RelationshipLabelStyle.gendered,
        'relationship_label_style',
        'gendered',
      );
      await round(
        setStyle,
        RelationshipLabelStyle.neutral,
        'relationship_label_style',
        'neutral',
      );

      // Card spacing and density.
      Future<void> setSpacing(TreeCardSpacing v) =>
          container.read(treeCardSpacingProvider.notifier).set(v);
      await round(
        setSpacing,
        TreeCardSpacing.compact,
        'tree_card_spacing',
        'compact',
      );
      await round(
        setSpacing,
        TreeCardSpacing.normal,
        'tree_card_spacing',
        'normal',
      );
      await round(
        setSpacing,
        TreeCardSpacing.spacious,
        'tree_card_spacing',
        'spacious',
      );

      Future<void> setDensity(TreeCardDensity v) =>
          container.read(treeCardDensityProvider.notifier).set(v);
      await round(
        setDensity,
        TreeCardDensity.compact,
        'tree_card_density',
        'compact',
      );
      await round(
        setDensity,
        TreeCardDensity.normal,
        'tree_card_density',
        'normal',
      );
      await round(
        setDensity,
        TreeCardDensity.spacious,
        'tree_card_density',
        'spacious',
      );

      // Photo fit.
      Future<void> setPhotoFit(PersonPhotoFitMode v) =>
          container.read(personPhotoFitModeProvider.notifier).set(v);
      await round(
        setPhotoFit,
        PersonPhotoFitMode.cover,
        'person_photo_fit_mode',
        'cover',
      );
      await round(
        setPhotoFit,
        PersonPhotoFitMode.contain,
        'person_photo_fit_mode',
        'contain',
      );

      // Line thickness.
      Future<void> setThickness(TreeLineThickness v) =>
          container.read(treeLineThicknessProvider.notifier).set(v);
      await round(
        setThickness,
        TreeLineThickness.thin,
        'tree_line_thickness',
        'thin',
      );
      await round(
        setThickness,
        TreeLineThickness.normal,
        'tree_line_thickness',
        'normal',
      );
      await round(
        setThickness,
        TreeLineThickness.thick,
        'tree_line_thickness',
        'thick',
      );

      // The three connector palettes share a wire vocabulary.
      Future<void> setPalette(
        AsyncNotifierProvider<dynamic, TreeConnectorPalette> provider,
        TreeConnectorPalette v,
      ) =>
          (container.read(provider.notifier)
                  as SettingsEntry<TreeConnectorPalette>)
              .set(v);
      final palettes = <(String, dynamic)>[
        ('tree_connector_palette', treeConnectorPaletteProvider),
        ('tree_spouse_connector_palette', treeSpouseConnectorPaletteProvider),
        ('tree_child_connector_palette', treeChildConnectorPaletteProvider),
      ];
      for (final (key, provider) in palettes) {
        await round(
          (v) => setPalette(provider, v),
          TreeConnectorPalette.classic,
          key,
          'classic',
        );
        await round(
          (v) => setPalette(provider, v),
          TreeConnectorPalette.forest,
          key,
          'forest',
        );
        await round(
          (v) => setPalette(provider, v),
          TreeConnectorPalette.ocean,
          key,
          'ocean',
        );
        await round(
          (v) => setPalette(provider, v),
          TreeConnectorPalette.sunset,
          key,
          'sunset',
        );
      }

      // Theme mode.
      Future<void> setTheme(AppThemeMode v) =>
          container.read(appThemeModeProvider.notifier).set(v);
      await round(setTheme, AppThemeMode.system, 'app_theme_mode', 'system');
      await round(setTheme, AppThemeMode.light, 'app_theme_mode', 'light');
      await round(setTheme, AppThemeMode.dark, 'app_theme_mode', 'dark');

      // Backup frequency.
      Future<void> setFrequency(BackupFrequency v) =>
          container.read(backupFrequencyProvider.notifier).set(v);
      await round(
        setFrequency,
        BackupFrequency.daily,
        'backup_frequency',
        'daily',
      );
      await round(
        setFrequency,
        BackupFrequency.weekly,
        'backup_frequency',
        'weekly',
      );
      await round(
        setFrequency,
        BackupFrequency.monthly,
        'backup_frequency',
        'monthly',
      );
    });

    test('bool, int and optional-string settings persist in kind', () async {
      final container = makeContainer();
      final prefs = await SharedPreferences.getInstance();

      await container.read(zoomOnLoadProvider.notifier).set(false);
      expect(prefs.getBool('zoom_on_load'), isFalse);

      await container.read(backupEncryptProvider.notifier).set(true);
      expect(prefs.getBool('backup_encrypt'), isTrue);

      await container.read(fanChartAncestorGenerationsProvider.notifier).set(8);
      expect(prefs.getInt('fan_chart_ancestor_generations'), 8);

      await container.read(defaultRootPersonIdProvider.notifier).set('p-42');
      expect(prefs.getString('default_root_person_id'), 'p-42');
    });
  });

  group('loading', () {
    test('falls back to the default when nothing is stored', () async {
      final container = makeContainer();
      expect(
        await container.read(dateDisplayFormatProvider.future),
        dateDisplayFormatDefault,
      );
      expect(await container.read(lastRootPersonIdProvider.future), isNull);
      expect(
        await container.read(fanChartAncestorGenerationsProvider.future),
        fanChartAncestorGenerationsDefault,
      );
    });

    test('falls back to the default on an unrecognized stored value', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'app_landing_view': 'skyfall',
        'date_display_format': 'full-date', // plausible-but-wrong spelling
        'backup_frequency': 'hourly',
      });
      final container = makeContainer();
      expect(
        await container.read(appLandingViewProvider.future),
        appLandingViewDefault,
      );
      expect(
        await container.read(dateDisplayFormatProvider.future),
        dateDisplayFormatDefault,
      );
      expect(
        await container.read(backupFrequencyProvider.future),
        backupFrequencyDefault,
      );
    });

    test('reads a value persisted by an earlier session', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'app_theme_mode': 'dark',
        'hide_years_for_living': true,
        'default_root_person_id': 'p-7',
      });
      final container = makeContainer();
      expect(
        await container.read(appThemeModeProvider.future),
        AppThemeMode.dark,
      );
      expect(await container.read(hideYearsForLivingProvider.future), isTrue);
      expect(await container.read(defaultRootPersonIdProvider.future), 'p-7');
    });
  });

  group('optional string entries', () {
    test('clearing or writing whitespace removes the stored key', () async {
      final container = makeContainer();
      final prefs = await SharedPreferences.getInstance();

      await container.read(defaultRootPersonIdProvider.notifier).set('p-1');
      expect(prefs.getString('default_root_person_id'), 'p-1');

      await container.read(defaultRootPersonIdProvider.notifier).set(null);
      expect(prefs.getString('default_root_person_id'), isNull);

      await container.read(defaultRootPersonIdProvider.notifier).set('p-2');
      await container.read(defaultRootPersonIdProvider.notifier).set('   ');
      expect(prefs.getString('default_root_person_id'), isNull);
      expect(await container.read(defaultRootPersonIdProvider.future), isNull);
    });
  });

  group('remembering the last root person', () {
    test('disabling forgets the stored person id', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'last_root_person_id': 'p-9',
      });
      final container = makeContainer();
      final prefs = await SharedPreferences.getInstance();

      await container.read(lastRootPersonIdProvider.future);
      await container.read(rememberLastRootPersonProvider.notifier).set(false);

      expect(prefs.getBool('remember_last_root_person'), isFalse);
      expect(prefs.getString('last_root_person_id'), isNull);
    });
  });

  group('SettingsEntry behaviour', () {
    test('a failed write restores the state to what is on disk', () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('flaky_key', 'disk');

      final container = ProviderContainer();
      addTearDown(container.dispose);

      final provider = AsyncNotifierProvider<FlakyEntry, String>(
        FlakyEntry.new,
      );
      final notifier = container.read(provider.notifier);
      await container.read(provider.future);
      expect(notifier.state.value, 'disk');

      notifier.failNextWrite();
      await expectLater(notifier.set('screen'), throwsStateError);
      // The UI must keep showing the persisted value, not the failed one.
      expect(notifier.state.value, 'disk');
      expect(prefs.getString('flaky_key'), 'disk');

      // And the entry recovers for the next write.
      await notifier.set('screen');
      expect(notifier.state.value, 'screen');
      expect(prefs.getString('flaky_key'), 'screen');
    });

    test(
      'rapid successive writes serialize: the last value wins on disk',
      () async {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        final provider = AsyncNotifierProvider<OrderedEntry, int>(
          OrderedEntry.new,
        );
        final notifier = container.read(provider.notifier);
        await container.read(provider.future);

        // Both writes are started without awaiting the first.
        final first = notifier.set(1);
        final second = notifier.set(2);
        await Future.wait([first, second]);

        expect(notifier.state.value, 2);
        expect(
          (await SharedPreferences.getInstance()).getInt('ordered_key'),
          2,
        );
        expect(OrderedEntry.log, [1, 2]);
      },
    );
  });
}

/// A string entry whose next write fails once, simulating a preferences
/// write error.
class FlakyEntry extends SettingsEntry<String> {
  FlakyEntry() : super(key: 'flaky_key', fallback: 'default');

  bool _failNext = false;

  void failNextWrite() => _failNext = true;

  @override
  Future<String> read(SharedPreferences prefs) async =>
      prefs.getString(key) ?? fallback;

  @override
  Future<void> write(SharedPreferences prefs, String value) async {
    if (_failNext) {
      _failNext = false;
      throw StateError('simulated preferences failure');
    }
    await prefs.setString(key, value);
  }
}

/// An int entry that records the order its writes actually run in.
class OrderedEntry extends SettingsEntry<int> {
  OrderedEntry() : super(key: 'ordered_key', fallback: 0);

  static final List<int> log = <int>[];

  @override
  Future<int> read(SharedPreferences prefs) async =>
      prefs.getInt(key) ?? fallback;

  @override
  Future<void> write(SharedPreferences prefs, int value) async {
    log.add(value);
    // Let the event loop interleave: without serialization a second write
    // could start while this one is still pending.
    await Future<void>.delayed(Duration.zero);
    await prefs.setInt(key, value);
  }
}
