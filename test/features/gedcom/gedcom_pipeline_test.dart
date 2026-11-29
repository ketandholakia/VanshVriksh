import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:vanshvriksh/data/database/app_database.dart';
import 'package:vanshvriksh/data/models/person_lifespan_policy.dart';
import 'package:vanshvriksh/data/models/person_projection.dart';
import 'package:vanshvriksh/data/models/tree_visibility_scope.dart';
import 'package:vanshvriksh/data/repositories/genealogy_repository.dart';
import 'package:vanshvriksh/data/repositories/relationship_repository.dart';
import 'package:vanshvriksh/data/models/duplicate_scoring.dart';
import 'package:vanshvriksh/features/gedcom/gedcom_decoder.dart';
import 'package:vanshvriksh/features/gedcom/gedcom_exporter.dart';
import 'package:vanshvriksh/features/gedcom/gedcom_importer.dart';
import 'package:vanshvriksh/features/gedcom/gedcom_parser.dart';
import 'package:vanshvriksh/features/integrity/genealogy_date.dart';
import 'package:vanshvriksh/features/integrity/chronology_validator.dart';
import 'package:vanshvriksh/data/models/relationship_edges.dart';
import '../../data/family_privacy_test.dart' show privacyPerson;
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vanshvriksh/data/providers/database_provider.dart';
import 'package:vanshvriksh/data/providers/tree_visibility_scope_provider.dart';
import 'package:vanshvriksh/features/integrity/integrity_check_providers.dart';
import '../../support/schema_expectations.dart' show expectedSchemaVersion;
import '../../support/test_database.dart';

void main() {
  test(
    'ANSEL prefix accents, spacing letters and malformed UTF never throw',
    () {
      final decoded = GedcomDecoding.decodeToString([
        ...ascii.encode('0 HEAD\n1 CHAR ANSEL\n1 NAME '),
        0xe2,
        0x65,
        0x20,
        0xa1,
        0xb1,
      ]);
      expect(decoded.text, contains('e\u0301 Łł'));
      expect(
        normalizeDuplicateName('Émile'),
        normalizeDuplicateName('E\u0301mile'),
      );
      expect(normalizeDuplicateName('ગુજરાતી'), 'ગુજરાતી');
      expect(
        GedcomDecoding.decodeToString([0xef, 0xbb, 0xbf, 0xff]).text,
        contains('\ufffd'),
      );
      for (final le in [true, false]) {
        const text = '0 HEAD\n1 CHAR UNICODE\n1 NAME Åse';
        final bytes = <int>[];
        for (final unit in text.codeUnits) {
          bytes.addAll(le ? [unit & 255, unit >> 8] : [unit >> 8, unit & 255]);
        }
        for (final bom in [true, false]) {
          final result = GedcomDecoding.decodeToString([
            if (bom) ...le ? [0xff, 0xfe] : [0xfe, 0xff],
            ...bytes,
          ]);
          expect(result.text, text);
        }
      }
    },
  );

  test(
    'CONT/CONC use the correct parent after nested subrecords and preserve spaces',
    () {
      final nodes = GedcomParser.parseLines([
        '\ufeff0 @I1@ INDI',
        '1 NAME Al',
        '2 CONC ice /Test/',
        '2 SOUR citation',
        '3 PAGE 2',
        '2 CONT Jr',
        '1 NOTE first ',
        '2 SOUR nested',
        '3 PAGE 3',
        '2 CONC second',
        '2 CONT third',
        '1 BIRT',
        '2 PLAC New',
        '3 CONC  York',
        '1 SOUR Source',
        '2 CONT Continued',
      ]);
      expect(nodes.single.getChild('NAME')!.value, 'Alice /Test/\nJr');
      expect(nodes.single.getChild('NOTE')!.value, 'first second\nthird');
      expect(
        nodes.single.getChild('BIRT')!.getChild('PLAC')!.value,
        'New York',
      );
      expect(nodes.single.getChild('SOUR')!.value, 'Source\nContinued');
    },
  );

  test('date bounds retain ranges and qualifiers and reject invalid dates', () {
    expect(
      GenealogyDate.parse('BET 1900 AND 1910').latest,
      DateTime.utc(1910, 12, 31),
    );
    expect(GenealogyDate.parse('BEF 1900').earliest, isNull);
    expect(GenealogyDate.parse('AFT 1900').latest, isNull);
    expect(GenealogyDate.parse('ABT 1900').earliest!.year, 1898);
    expect(GenealogyDate.parse('31 FEB 1900').date, isNull);
    expect(GenealogyDate.parse('BET 1920 AND 1900').date, isNull);
  });

  group('atomic SQLite pipeline', () {
    late AppDatabase db;
    setUp(() async {
      db = await createTestDatabase();
    });
    tearDown(() => db.close());
    Future<GedcomImportReport> load(String text, {String? batchId}) =>
        GedcomImporter(db).importBytes(
          [0xef, 0xbb, 0xbf, ...utf8.encode(text)],
          'default-tree',
          batchId: batchId,
        );

    test('chronology distinguishes certain, overlapping and open bounds', () {
      List<ChronologyWarning> check(String parentDate, String childDate) {
        final parent = privacyPerson(
          'parent',
        ).copyWith(birthDateQualifier: Value(parentDate));
        final child = privacyPerson(
          'child',
        ).copyWith(birthDateQualifier: Value(childDate));
        return validateChronology(
          people: {'parent': parent, 'child': child},
          families: [],
          parentage: [
            const ParentChildRelationship(
              linkId: 'l',
              familyId: 'f',
              parentId: 'parent',
              childId: 'child',
              relationshipType: 'biological',
            ),
          ],
        );
      }

      expect(
        check('AFT 1950', 'BEF 1900').single.code,
        'childBeforeParentBirth',
      );
      expect(check('ABT 1900', 'EST 1912'), isEmpty);
      expect(check('BEF 1900', 'AFT 1910'), isEmpty);
      expect(check('BET 1900 AND 1905', 'CAL 1910'), isEmpty);
    });

    test(
      'integrity provider exposes chronology to owner but not shared redacted profiles',
      () async {
        await load('''0 @A@ INDI
1 NAME Secret /Person/
1 BIRT
2 DATE 2000
0 @F@ FAM
1 HUSB @A@
1 MARR
2 DATE 1900''');
        for (final scope in [
          TreeVisibilityScope.owner,
          TreeVisibilityScope.sharedViewer,
        ]) {
          final container = ProviderContainer(
            overrides: [
              databaseProvider.overrideWithValue(db),
              treeVisibilityScopeProvider.overrideWithValue(scope),
            ],
          );
          try {
            final issues = await container.read(integrityIssuesProvider.future);
            expect(
              issues.any((i) => i.title == 'marriageBeforeBirth'),
              scope == TreeVisibilityScope.owner,
            );
          } finally {
            container.dispose();
          }
        }
      },
    );

    test(
      'mid-batch persistence failure rolls back people, notes, families and markers',
      () async {
        await db.customStatement(
          "CREATE TRIGGER reject_import_child BEFORE INSERT ON family_children_v2 BEGIN SELECT RAISE(ABORT, 'test failure'); END",
        );
        await expectLater(
          load('''0 @A@ INDI
1 NAME Parent /Test/
1 NOTE A note
0 @B@ INDI
1 NAME Child /Test/
0 @F@ FAM
1 HUSB @A@
1 CHIL @B@'''),
          throwsA(isA<Exception>()),
        );
        expect(await db.select(db.genealogyPersons).get(), isEmpty);
        expect(await db.select(db.familiesV2).get(), isEmpty);
        expect(await db.select(db.researchNotes).get(), isEmpty);
        expect(await db.select(db.duplicateMarkers).get(), isEmpty);
      },
    );

    test(
      'notes, sources, identifiers, GEDCOM 7 dates and undated evidence survive',
      () async {
        final report = await load('''0 HEAD
1 GEDC
2 VERS 7.0
0 @I1@ INDI
1 NAME Émile /Test/
1 _UID external-uid
1 REFN external-ref
1 AFN external-afn
1 BIRT
2 DATE BET 1800 AND 1810
2 PLAC New
3 CONC  York
1 DEAT Y
1 NOTE @N1@
1 SOUR @S1@
2 PAGE 42
0 @I2@ INDI
1 NAME Burial /Only/
1 BURI
0 @I3@ INDI
1 NAME Cremation /Only/
1 CREM
0 @I4@ INDI
1 NAME Private /Person/
1 RESN confidential
0 @N1@ NOTE First
1 CONT Second
0 @S1@ SOUR
1 TITL Source
2 CONT title
1 TEXT Evidence
0 TRLR''');
        expect(report.people, 4);
        expect(report.sources, 1);
        expect(report.notes, greaterThanOrEqualTo(7));
        final people = await db.select(db.genealogyPersons).get();
        final emile = people.firstWhere((p) => p.firstName == 'Émile');
        expect(emile.uuid, 'external-uid');
        expect(emile.birthPlace, 'New York');
        expect(emile.notes, 'First\nSecond');
        final notes = (await db.select(db.researchNotes).get())
            .map((n) => n.noteText)
            .join('\n');
        expect(notes, contains('external-ref'));
        expect(notes, contains('external-afn'));
        expect(notes, contains('PAGE: 42'));
        expect(notes, contains('Source\ntitle'));
        final graph = await RelationshipRepository(
          db,
        ).loadFamilyGraph('default-tree');
        expect(
          graph.node(emile.id)!.lifespan.reason,
          LifespanReason.explicitDeath,
        );
        for (final p in people.where(
          (p) => p.firstName == 'Burial' || p.firstName == 'Cremation',
        )) {
          expect(p.isLiving, isTrue);
          expect(
            graph.node(p.id)!.lifespan.reason,
            LifespanReason.burialOrCremationEvent,
          );
        }
        final output = const GedcomExporter().exportGraph(graph);
        expect(output, contains('2 DATE BET 1800 AND 1810'));
        expect(output, isNot(contains('Private')));
      },
    );

    test(
      'canonical same-sex slots, single parent, PEDI and multiple unions',
      () async {
        final report = await load('''0 @A@ INDI
1 NAME Alex /Parent/
1 SEX F
0 @B@ INDI
1 NAME Blair /Parent/
1 SEX F
0 @C@ INDI
1 NAME Casey /Child/
1 FAMC @F1@
2 PEDI adopted
0 @D@ INDI
1 NAME Drew /Child/
1 FAMC @F1@
2 PEDI foster
0 @E@ INDI
1 NAME Ellis /Child/
0 @F@ INDI
1 NAME Fin /Child/
0 @F1@ FAM
1 HUSB @B@
1 WIFE @A@
1 MARR
2 DATE ABT 1950
1 DIV
2 DATE AFT 1960
1 CHIL @C@
1 CHIL @D@
1 CHIL @E@
2 PEDI step
1 CHIL @F@
2 PEDI birth
0 @F2@ FAM
1 HUSB @A@
1 CHIL @MISSING@''');
        expect(report.people, 6);
        expect(report.families, 2);
        expect(report.childLinks, 4);
        expect(report.warnings.join(), contains('@MISSING@'));
        final families = await db.select(db.familiesV2).get();
        final couple = families.firstWhere((f) => f.husbandId != null);
        expect(couple.husbandId!.compareTo(couple.wifeId!), lessThan(0));
        expect(couple.marriageDateQualifier, 'ABT 1950');
        expect(couple.divorceDateQualifier, 'AFT 1960');
        expect(
          families.singleWhere((f) => f.husbandId == null).wifeId,
          report.personIds['@A@'],
        );
        expect(
          (await db.select(db.familyChildrenV2).get())
              .map((c) => c.relationshipType)
              .toSet(),
          {'adopted', 'foster', 'step', 'biological'},
        );
      },
    );

    test(
      'overlapping imports insert separately and emit review markers with context',
      () async {
        const data = '''0 @A@ INDI
1 NAME Émile /Parent/
1 BIRT
2 DATE 1900
0 @B@ INDI
1 NAME Zoe /Child/
1 BIRT
2 DATE 1930
0 @F@ FAM
1 HUSB @A@
1 CHIL @B@''';
        final first = await load(data);
        final second = await load(data.replaceAll('Émile', 'Emile'));
        expect(first.duplicateMarkers, 0);
        expect(second.duplicateMarkers, greaterThanOrEqualTo(2));
        expect((await db.select(db.genealogyPersons).get()).length, 4);
        final markers = await db.select(db.duplicateMarkers).get();
        expect(markers.length, second.duplicateMarkers);
        expect(
          markers.any((m) => m.reason!.contains('1 shared parent names')),
          isTrue,
        );
      },
    );

    test(
      'three-generation cycle is quarantined; ancestor merge is blocked atomically',
      () async {
        final report = await load('''0 @A@ INDI
1 NAME Same /Person/
0 @B@ INDI
1 NAME Middle /Person/
0 @C@ INDI
1 NAME Same /Person/
0 @F1@ FAM
1 HUSB @A@
1 CHIL @B@
0 @F2@ FAM
1 HUSB @B@
1 CHIL @C@
0 @F3@ FAM
1 HUSB @C@
1 CHIL @A@''');
        expect(report.people, 3);
        expect(report.childLinks, 2);
        expect(report.quarantinedCyclicEdges.length, 1);
        expect(report.unsafeMergeCandidates.length, 1);
        final repo = GenealogyRepository(db);
        for (final reverse in [false, true]) {
          await expectLater(
            repo.mergePeople(
              survivorId: report.personIds[reverse ? '@C@' : '@A@']!,
              duplicateId: report.personIds[reverse ? '@A@' : '@C@']!,
            ),
            throwsStateError,
          );
        }
        expect(
          (await db.select(db.genealogyPersons).get()).where(
            (p) => p.isDeleted,
          ),
          isEmpty,
        );
        expect((await db.select(db.familyChildrenV2).get()).length, 2);
      },
    );

    test(
      'qualifier-aware chronology reports contradictions, not overlapping uncertainty',
      () async {
        final report = await load('''0 @M@ INDI
1 NAME Mother /Test/
1 SEX F
1 BIRT
2 DATE 1900
1 DEAT
2 DATE BEF 1920
0 @F@ INDI
1 NAME Father /Test/
1 SEX M
1 BIRT
2 DATE 1900
1 DEAT
2 DATE 1 JAN 1920
0 @C@ INDI
1 NAME Child /Test/
1 BIRT
2 DATE 1922
0 @Y@ INDI
1 NAME Young /Parent/
1 BIRT
2 DATE 1915
0 @D@ INDI
1 NAME Contradiction /Dates/
1 BIRT
2 DATE AFT 1930
1 DEAT
2 DATE BEF 1900
0 @U@ INDI
1 NAME Uncertain /Dates/
1 BIRT
2 DATE ABT 1900
1 DEAT
2 DATE EST 1899
0 @F1@ FAM
1 HUSB @F@
1 WIFE @M@
1 MARR
2 DATE BEF 1890
1 CHIL @C@
0 @F2@ FAM
1 HUSB @Y@
1 CHIL @C@''');
        final codes = report.chronologyWarnings.map((w) => w.code).toList();
        expect(codes.where((c) => c == 'childAfterParentDeath').length, 2);
        expect(
          codes,
          containsAll([
            'parentUnder12',
            'deathBeforeBirth',
            'marriageBeforeBirth',
          ]),
        );
        expect(
          report.chronologyWarnings.where(
            (w) => w.personId == report.personIds['@U@'],
          ),
          isEmpty,
        );
        expect(report.childLinks, 2);
      },
    );

    test(
      'replayed namespace fails atomically; read-only import rejects before writing',
      () async {
        const data = '0 @I1@ INDI\n1 NAME Original /Test/';
        final first = await load(data, batchId: 'replay');
        await expectLater(
          load(data, batchId: 'replay'),
          throwsA(isA<Exception>()),
        );
        expect((await db.select(db.genealogyPersons).get()).length, 1);
        final row = (await db.select(db.genealogyPersons).get()).single;
        expect(row.id, first.personIds['@I1@']);
        await expectLater(
          GedcomImporter(
            db,
            scope: TreeVisibilityScope.sharedViewer,
          ).importBytes(utf8.encode(data), 'default-tree'),
          throwsA(isA<ReadOnlyProjectionException>()),
        );
        expect(db.schemaVersion, expectedSchemaVersion);
      },
    );
  });
}
