import 'package:flutter_test/flutter_test.dart';
import 'package:drift/drift.dart';
import 'package:vanshvriksh/data/models/person_lifespan_policy.dart';
import 'package:vanshvriksh/data/database/app_database.dart';
import 'package:vanshvriksh/data/models/family_graph.dart';
import 'package:vanshvriksh/features/gedcom/gedcom_exporter.dart';

import '../../data/family_privacy_test.dart'
    show privacyGraph, privacyPerson, reference;

void main() {
  test(
    'age heuristic stays visible but never exports recorded death evidence',
    () {
      final person = privacyPerson(
        'Ancestor',
      ).copyWith(birthDate: Value(DateTime(reference.year - 120)));
      final graph = FamilyGraph.build(
        people: {person.id: person},
        families: [],
        childLinks: [],
        now: reference,
      );
      for (final scope in [
        TreeVisibilityScope.owner,
        TreeVisibilityScope.sharedViewer,
        TreeVisibilityScope.publicLink,
        TreeVisibilityScope.gedcomExportRedacted,
      ]) {
        final projected = graph.forScope(scope, now: reference);
        final node = projected.node(person.id)!;
        expect(node.isRedacted, isFalse);
        expect(node.lifespan.isLiving, isFalse);
        expect(node.lifespan.reason, LifespanReason.ageThreshold);
        for (final mode in GedcomPrivacyMode.values) {
          final output = GedcomExporter(
            privacyMode: mode,
          ).exportGraph(projected);
          expect(output, contains('1 NAME Ancestor'));
          expect(output, isNot(contains('1 DEAT')));
        }
      }
    },
  );

  test('recorded undated evidence emits exactly one DEAT Y', () {
    for (final type in [null, 'DEAT', 'BURI', 'CREM']) {
      final person = privacyPerson('Deceased', living: type != null);
      final graph = FamilyGraph.build(
        people: {person.id: person},
        families: [],
        childLinks: [],
        now: reference,
        events: [
          if (type != null)
            Event(
              id: 'e',
              personId: person.id,
              eventType: type,
              isPrimary: false,
              createdAt: reference,
              updatedAt: reference,
            ),
        ],
      );
      final output = const GedcomExporter().exportGraph(graph);
      expect(RegExp(r'1 DEAT Y').allMatches(output).length, 1);
    }
  });

  test(
    'qualifier-only death is retained as a subrecord, without duplicate DEAT Y',
    () {
      final person = privacyPerson(
        'Qualified',
      ).copyWith(deathDateQualifier: const Value('BEF 1900'));
      final graph = FamilyGraph.build(
        people: {person.id: person},
        families: [],
        childLinks: [],
      );
      final output = const GedcomExporter().exportGraph(graph);
      expect(output, contains('1 DEAT\r\n2 DATE BEF 1900'));
      expect(output, isNot(contains('1 DEAT Y')));
    },
  );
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
