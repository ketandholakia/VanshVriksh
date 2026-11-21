/// Iterative reachability and Kahn topological validation for ancestry only.
class AncestryDag {
  final Map<String, Set<String>> children = {};

  bool reaches(String from, String to) {
    final pending = [from];
    final seen = <String>{};
    while (pending.isNotEmpty) {
      final id = pending.removeLast();
      if (id == to) return true;
      if (seen.add(id)) pending.addAll(children[id] ?? const <String>{});
    }
    return false;
  }

  bool canMerge(String a, String b) => !reaches(a, b) && !reaches(b, a);

  bool tryAddAll(Iterable<String> parents, String child) {
    final values = parents.toSet();
    if (values.any((parent) => reaches(child, parent))) return false;
    for (final parent in values) {
      children.putIfAbsent(parent, () => {}).add(child);
    }
    return true;
  }

  bool get isAcyclic {
    final degrees = <String, int>{};
    for (final entry in children.entries) {
      degrees.putIfAbsent(entry.key, () => 0);
      for (final child in entry.value) {
        degrees[child] = (degrees[child] ?? 0) + 1;
      }
    }
    final queue = degrees.keys.where((id) => degrees[id] == 0).toList();
    var visited = 0;
    while (queue.isNotEmpty) {
      final id = queue.removeLast();
      visited++;
      for (final child in children[id] ?? const <String>{}) {
        degrees[child] = degrees[child]! - 1;
        if (degrees[child] == 0) queue.add(child);
      }
    }
    return visited == degrees.length;
  }
}
