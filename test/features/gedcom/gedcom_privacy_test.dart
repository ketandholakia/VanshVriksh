import 'package:flutter_test/flutter_test.dart';
import 'package:vanshvriksh/data/models/family_graph.dart';
import 'package:vanshvriksh/features/gedcom/gedcom_exporter.dart';

import '../../data/family_privacy_test.dart' show privacyGraph;

void main() {
  test('default anonymizes living, omits private, preserves FAM structure', () {
    final output = const GedcomExporter().exportGraph(privacyGraph());
    expect(output, contains('1 NAME Living //'));
    expect(output, isNot(contains('Private')));
    expect(output, isNot(contains('Parent')));
    expect(output, isNot(contains('Secret')));
    expect(output, isNot(contains('1 BIRT')));
    expect(output, isNot(contains('1 NOTE')));
    expect(output, isNot(contains('1 OCCU')));
    expect(output, isNot(contains('1 RESI')));
    expect(output, contains('1 FAMS @F1@'));
    expect(output, contains('1 FAMC @F1@'));
    expect(output, contains('0 @F1@ FAM'));
    expect(output, contains('1 CHIL @I'));
    expect(output, isNot(contains('1 WIFE')));
  });
  test(
    'includeLiving keeps living details but still omits private records',
    () {
      final output = const GedcomExporter(
        privacyMode: GedcomPrivacyMode.includeLiving,
      ).exportGraph(privacyGraph());
      expect(output, contains('1 NAME Parent'));
      expect(output, contains('1 BIRT'));
      expect(output, contains('Secret city'));
      expect(output, contains('Secret notes'));
      expect(output, isNot(contains('1 NAME Private')));
      expect(output, isNot(contains('Private union details')));
    },
  );
  test('only includeAllWithPrivate opts into private individuals', () {
    final output = const GedcomExporter().exportGraph(
      privacyGraph(),
      privacyMode: GedcomPrivacyMode.includeAllWithPrivate,
    );
    expect(output, contains('1 NAME Private'));
    expect(output, contains('Private union details'));
  });
  test('an export opt-in cannot restore a graph that was already redacted', () {
    final output = const GedcomExporter(
      privacyMode: GedcomPrivacyMode.includeAllWithPrivate,
    ).exportGraph(privacyGraph(scope: TreeVisibilityScope.sharedViewer));
    expect(output, contains('1 NAME Living //'));
    expect(output, isNot(contains('Secret')));
  });
}
