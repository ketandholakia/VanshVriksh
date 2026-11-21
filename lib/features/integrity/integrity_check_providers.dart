import 'chronology_validator.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_constants.dart';
import '../../data/providers/family_graph_provider.dart';
import '../../data/models/ancestry_dag.dart';
import '../../data/providers/relationship_repository_provider.dart';

class IntegrityIssue {
  const IntegrityIssue({
    required this.severity,
    required this.title,
    required this.description,
    this.personId,
  });

  final String severity;
  final String title;
  final String description;
  final String? personId;
}

final integrityIssuesProvider = FutureProvider<List<IntegrityIssue>>((
  ref,
) async {
  final relationshipRepo = ref.watch(relationshipRepositoryProvider);
  final graph = await ref.watch(
    familyGraphProvider(AppConstants.defaultTreeId).future,
  );
  final people = graph.people.values.toList();
  final byId = graph.people;
  final allLinks = await relationshipRepo.getParentChildRelationships(
    AppConstants.defaultTreeId,
  );
  final parentChildLinks = allLinks
      .where(
        (link) => graph.contains(link.parentId) && graph.contains(link.childId),
      )
      .toList();
  final issues = <IntegrityIssue>[];
  final families = graph.visibleFamilies;
  issues.addAll(
    validateChronology(
      people: byId,
      parentage: parentChildLinks,
      families: families,
    ).map(
      (warning) => IntegrityIssue(
        severity: 'warning',
        title: warning.code,
        description: warning.message,
        personId: warning.personId,
      ),
    ),
  );

  final dag = AncestryDag();
  for (final edge in parentChildLinks) {
    dag.children.putIfAbsent(edge.parentId, () => {}).add(edge.childId);
  }
  if (!dag.isAcyclic) {
    issues.add(
      IntegrityIssue(
        severity: 'error',
        title: 'Circular parent-child chain',
        description:
            'A circular parent-child chain exists in the current tree.',
        personId: people.isEmpty ? null : people.first.id,
      ),
    );
  }

  return issues;
});
