import '../database/app_database.dart';
import 'person_lifespan_policy.dart';
import 'tree_visibility_scope.dart';

final class ReadOnlyProjectionException extends StateError {
  ReadOnlyProjectionException() : super('This person projection is read-only.');
}

void requireEditorScope(TreeVisibilityScope scope) {
  if (scope != TreeVisibilityScope.owner &&
      scope != TreeVisibilityScope.collaborator) {
    throw ReadOnlyProjectionException();
  }
}

/// Read model, deliberately neither a Drift companion nor PersonSaveData.
final class PersonProjection {
  const PersonProjection({
    required this.person,
    required this.isRedacted,
    required this.scope,
    required this.lifespan,
  });
  final GenealogyPerson person;
  final bool isRedacted;
  final TreeVisibilityScope scope;
  final LifespanAssessment lifespan;
  bool get canEdit =>
      !isRedacted &&
      (scope == TreeVisibilityScope.owner ||
          scope == TreeVisibilityScope.collaborator);

  void requireCanEdit() {
    if (!canEdit) throw ReadOnlyProjectionException();
  }
}
