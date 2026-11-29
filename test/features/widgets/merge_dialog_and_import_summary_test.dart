// Widget tests for the duplicate merge dialog and the GEDCOM import
// summary presentation — the interactive UI the refactor-heavy features
// depend on, previously covered only through repository-level tests.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:vanshvriksh/data/database/app_database.dart';
import 'package:vanshvriksh/data/models/duplicate_scoring.dart';
import 'package:vanshvriksh/features/duplicates/duplicate_merge_dialog.dart';
import 'package:vanshvriksh/features/gedcom/gedcom_importer.dart';
import 'package:vanshvriksh/features/settings/gedcom_tools.dart';

GenealogyPerson _person({
  required String id,
  required String firstName,
  String? lastName,
  DateTime? birthDate,
  String? birthPlace,
}) {
  return GenealogyPerson(
    id: id,
    firstName: firstName,
    lastName: lastName,
    displayNameFormat: 'birth_married',
    gender: 'unknown',
    birthDate: birthDate,
    birthPlace: birthPlace,
    isLiving: true,
    isPrivate: false,
    privacyLevel: 0,
    treeId: 'default-tree',
    uuid: 'uuid-$id',
    isDeleted: false,
    createdAt: DateTime(2020),
    updatedAt: DateTime(2020),
  );
}

DuplicateCandidate _candidate() {
  // The first record is more complete, so it becomes the primary/survivor;
  // the second contributes the birth place the survivor is missing.
  return scoreDuplicate(
    _person(
      id: 'a',
      firstName: 'John',
      lastName: 'Smith',
      birthDate: DateTime(1900, 3, 1),
    ),
    _person(id: 'b', firstName: 'Jon', lastName: 'Smith', birthPlace: 'Surat'),
    sharedParents: 1,
    sharedPartners: 0,
  )!;
}

void main() {
  group('DuplicateMergeDialog', () {
    Future<DuplicateMergeSelection?> pumpAndPick(
      WidgetTester tester, {
      required Future<DuplicateMergeSelection?> Function(BuildContext) open,
    }) async {
      DuplicateMergeSelection? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: FilledButton(
                  onPressed: () async {
                    result = await open(context);
                  },
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return result;
    }

    testWidgets('shows both records and per-field previews', (tester) async {
      await pumpAndPick(
        tester,
        open: (context) => showDuplicateMergeDialog(
          context,
          candidate: _candidate(),
          title: 'Merge review',
        ),
      );

      expect(find.text('Merge review'), findsOneWidget);
      expect(find.text('John Smith'), findsWidgets);
      expect(find.text('Jon Smith'), findsWidgets);
      // The field preview marks the record missing data as taken from source.
      expect(find.textContaining('from source'), findsWidgets);
      expect(find.text('Merge'), findsOneWidget);
    });

    testWidgets('flipping the survivor and a field source reaches the result', (
      tester,
    ) async {
      DuplicateMergeSelection? result;
      await pumpAndPick(
        tester,
        open: (context) async {
          result = await showDuplicateMergeDialog(
            context,
            candidate: _candidate(),
            title: 'Merge review',
          );
          return result;
        },
      );

      // Keep the second record instead of the primary.
      await tester.tap(find.text('Jon Smith').first);
      await tester.pumpAndSettle();
      // Take the birth date from the other record. The source-choice rows
      // are ordered birth date, death date, birth place, current place, bio,
      // notes — so the first "Use source" chip is the birth date one. It
      // sits below the fold of the dialog's scroll view.
      await tester.ensureVisible(find.text('Use source').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use source').first);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Merge'));
      await tester.pumpAndSettle();

      expect(result, isNotNull);
      expect(result!.keepPrimary, isFalse);
      expect(result!.preferredBirthDateSource, 'secondary');
      expect(result!.preferredDeathDateSource, 'primary');
      expect(result!.preferredNotesSource, 'primary');
    });

    testWidgets('cancel returns nothing', (tester) async {
      DuplicateMergeSelection? result;
      await pumpAndPick(
        tester,
        open: (context) async {
          result = await showDuplicateMergeDialog(
            context,
            candidate: _candidate(),
            title: 'Merge review',
          );
          return result;
        },
      );

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(result, isNull);
    });
  });

  group('GEDCOM import summary', () {
    test('summary text carries the counts', () {
      const report = GedcomImportReport(
        people: 12,
        families: 4,
        childLinks: 9,
        notes: 7,
        sources: 3,
        duplicateMarkers: 2,
      );
      final text = gedcomImportSummaryText(report);
      expect(text, contains('12 people'));
      expect(text, contains('4 families'));
      expect(text, contains('9 child links'));
      expect(text, contains('2 duplicate pairs need review'));
      expect(text, isNot(contains('quarantined')));
    });

    test('warning summary appends the breakdown', () {
      const report = GedcomImportReport(
        people: 1,
        families: 0,
        childLinks: 0,
        duplicateMarkers: 0,
        warnings: ['Dangling INDI reference @X@.'],
        quarantinedCyclicEdges: [],
        chronologyWarnings: [],
        unsafeMergeCandidates: [],
      );
      expect(gedcomImportSummaryText(report), contains('quarantined'));
    });

    test('warning lines cover every category', () {
      const report = GedcomImportReport(
        people: 1,
        families: 0,
        childLinks: 0,
        warnings: ['parser went sideways'],
        quarantinedCyclicEdges: [],
        chronologyWarnings: [],
        unsafeMergeCandidates: [],
      );
      expect(
        gedcomImportWarningLines(report),
        containsAll(['parser went sideways']),
      );
    });

    testWidgets('details dialog lists the warnings', (tester) async {
      const report = GedcomImportReport(
        people: 1,
        families: 0,
        childLinks: 0,
        warnings: ['Dangling INDI reference @X@.'],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: FilledButton(
                  onPressed: () => showGedcomImportWarnings(context, report),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text('GEDCOM import warnings'), findsOneWidget);
      expect(find.textContaining('Dangling INDI reference'), findsOneWidget);

      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(find.text('GEDCOM import warnings'), findsNothing);
    });
  });
}
