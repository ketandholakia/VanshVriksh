import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/tree_visibility_scope.dart';

/// A policy input, not authorization. Sharing overrides this in a ProviderScope.
final treeVisibilityScopeProvider = Provider<TreeVisibilityScope>(
  (ref) => TreeVisibilityScope.owner,
);
