import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/extensions/genealogy_person_extensions.dart';
import '../../data/database/app_database.dart';
import '../settings/app_settings_provider.dart';
import 'tree_providers.dart';

/// Lifecycle host for chart pages that centre on a selectable root person.
///
/// Both the family tree and the fan chart apply the root person their route
/// named on open, and on close either keep that selection (so the next chart
/// opens where the user left it) or clear it when "remember last root" is
/// off. This mixin is that behaviour once.
mixin TreeRootPersonHost<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  /// The root person id the route named, if any.
  String? get routeRootPersonId => null;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      final rootPersonId = routeRootPersonId;
      if (rootPersonId != null) {
        ref
            .read(selectedRootPersonIdProvider.notifier)
            .setRootPersonId(rootPersonId);
      }
    });
  }

  @override
  void dispose() {
    final rememberRootEnabled =
        ref.read(rememberLastRootPersonProvider).value ??
        rememberLastRootPersonDefault;
    if (!rememberRootEnabled) {
      ref.read(selectedRootPersonIdProvider.notifier).setRootPersonId(null);
    }
    super.dispose();
  }
}

/// The display settings every chart page reads, plus the resolved root
/// person id.
///
/// One call in `build` replaces the eight copy-pasted provider watches and
/// the root resolution chain each page carried. The resolution order is
/// load-bearing: an in-session selection beats the route parameter, which
/// beats the remembered root (only while remembering is enabled), which beats
/// the default root, which beats the first person in the tree.
typedef TreeChartPageState = ({
  String? rootId,
  DateDisplayFormat dateFormat,
  RelationshipLabelStyle labelStyle,
  PersonPhotoFitMode photoFitMode,
  TreeCardSpacing spacing,
  TreeCardDensity density,
  TreeLineThickness lineThickness,
  bool hideYearsForLiving,
  bool zoomOnLoad,
});

TreeChartPageState watchTreeChartPageState(
  WidgetRef ref, {
  required String? routeRootPersonId,
}) {
  final selectedRootId = ref.watch(selectedRootPersonIdProvider);
  final firstPerson = ref.watch(firstPersonProvider).asData?.value;
  final savedRootId = ref.watch(lastRootPersonIdProvider).value;
  final defaultRootId = ref.watch(defaultRootPersonIdProvider).value;
  final rememberRootEnabled =
      ref.watch(rememberLastRootPersonProvider).value ??
      rememberLastRootPersonDefault;
  final rootId =
      selectedRootId ??
      routeRootPersonId ??
      (rememberRootEnabled ? savedRootId : null) ??
      defaultRootId ??
      firstPerson?.id;
  return (
    rootId: rootId,
    dateFormat:
        ref.watch(dateDisplayFormatProvider).value ?? dateDisplayFormatDefault,
    labelStyle:
        ref.watch(relationshipLabelStyleProvider).value ??
        relationshipLabelStyleDefault,
    photoFitMode:
        ref.watch(personPhotoFitModeProvider).value ??
        personPhotoFitModeDefault,
    spacing: ref.watch(treeCardSpacingProvider).value ?? treeCardSpacingDefault,
    density: ref.watch(treeCardDensityProvider).value ?? treeCardDensityDefault,
    lineThickness:
        ref.watch(treeLineThicknessProvider).value ?? treeLineThicknessDefault,
    hideYearsForLiving:
        ref.watch(hideYearsForLivingProvider).value ??
        hideYearsForLivingDefault,
    zoomOnLoad: ref.watch(zoomOnLoadProvider).value ?? zoomOnLoadDefault,
  );
}

/// The dropdown every chart page uses to pick its root person.
class RootPersonSelector extends StatelessWidget {
  const RootPersonSelector({
    super.key,
    required this.people,
    required this.selectedPersonId,
    required this.onChanged,
    this.icon = Icons.account_tree_outlined,
  });

  final List<GenealogyPerson> people;
  final String selectedPersonId;
  final ValueChanged<String?> onChanged;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Material(
      elevation: 1,
      color: Theme.of(context).colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: DropdownButtonFormField<String>(
          initialValue: selectedPersonId,
          decoration: InputDecoration(
            labelText: 'Root Person',
            prefixIcon: Icon(icon),
          ),
          items: people
              .map(
                (person) => DropdownMenuItem(
                  value: person.id,
                  child: Text(person.fullName),
                ),
              )
              .toList(),
          onChanged: onChanged,
        ),
      ),
    );
  }
}

/// The hint banner under the root selector.
class ChartHintCard extends StatelessWidget {
  const ChartHintCard({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              const Icon(Icons.touch_app_outlined),
              const SizedBox(width: 10),
              Expanded(child: Text(text)),
            ],
          ),
        ),
      ),
    );
  }
}

/// The empty state a chart shows before the tree has any people.
class EmptyChartView extends StatelessWidget {
  const EmptyChartView({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    required this.onAddPerson,
  });

  final IconData icon;
  final String title;
  final String message;
  final VoidCallback onAddPerson;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 76, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 16),
            Text(
              title,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: onAddPerson,
              icon: const Icon(Icons.person_add_alt_1),
              label: const Text('Add First Person'),
            ),
          ],
        ),
      ),
    );
  }
}
