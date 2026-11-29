// Diagnostic: the demo GEDCOM file pushed to the emulator for screenshots
// was reported to trigger an "app is not responding" during import.
// This test runs the exact bytes through the same decode → parse → import
// pipeline the app uses, so a hang or failure here reproduces it on the host.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:vanshvriksh/core/constants/app_constants.dart';
import 'package:vanshvriksh/data/database/app_database.dart';
import 'package:vanshvriksh/features/gedcom/gedcom_decoder.dart';
import 'package:vanshvriksh/features/gedcom/gedcom_importer.dart';
import 'package:vanshvriksh/features/gedcom/gedcom_parser.dart';

import '../../support/test_database.dart';

const String _sampleGedcom = '''
0 HEAD
1 SOUR VANSHVRIKSH
2 NAME VanshVriksh sample family
1 GEDC
2 VERS 5.5.1
2 FORM LINEAGE-LINKED
1 CHAR UTF-8
1 DATE 29 NOV 2026
0 @I1@ INDI
1 NAME Rameshbhai /Patel/
1 SEX M
1 BIRT
2 DATE 12 MAR 1938
2 PLAC Ahmedabad, Gujarat, India
1 DEAT
2 DATE 4 NOV 2001
2 PLAC Ahmedabad, Gujarat, India
1 BUR
2 DATE 6 NOV 2001
2 PLAC Ahmedabad, Gujarat, India
1 FAMS @F1@
1 NOTE Schoolteacher in Kheda district for 34 years; the family moved to Ahmedabad in 1955.
0 @I2@ INDI
1 NAME Kokilaben /Patel/
1 SEX F
1 BIRT
2 DATE 23 JUL 1942
2 PLAC Nadiad, Gujarat, India
1 FAMS @F1@
0 @I3@ INDI
1 NAME Nirav Rameshbhai /Patel/
1 SEX M
1 BIRT
2 DATE 18 SEP 1965
2 PLAC Ahmedabad, Gujarat, India
1 FAMC @F1@
1 FAMS @F2@
0 @I4@ INDI
1 NAME Hetal Rameshbhai /Patel/
1 SEX F
1 BIRT
2 DATE 30 JAN 1969
2 PLAC Ahmedabad, Gujarat, India
1 FAMC @F1@
1 FAMS @F3@
0 @I5@ INDI
1 NAME Kalpesh Rameshbhai /Patel/
1 SEX M
1 BIRT
2 DATE 5 AUG 1974
2 PLAC Ahmedabad, Gujarat, India
1 FAMC @F1@
1 FAMS @F4@
0 @I6@ INDI
1 NAME Meera /Shah/
1 SEX F
1 BIRT
2 DATE 2 MAY 1968
2 PLAC Mumbai, Maharashtra, India
1 FAMS @F2@
0 @I7@ INDI
1 NAME Jignesh /Mehta/
1 SEX M
1 BIRT
2 DATE 14 OCT 1966
2 PLAC Vadodara, Gujarat, India
1 FAMS @F3@
0 @I8@ INDI
1 NAME Aarav Nirav /Patel/
1 SEX M
1 BIRT
2 DATE 21 JUN 1993
2 PLAC Ahmedabad, Gujarat, India
1 FAMC @F2@
1 FAMS @F5@
1 NOTE Paediatrician at Civil Hospital, Ahmedabad.
0 @I9@ INDI
1 NAME Riya Nirav /Patel/
1 SEX F
1 BIRT
2 DATE 3 DEC 1996
2 PLAC Ahmedabad, Gujarat, India
1 FAMC @F2@
1 FAMS @F6@
0 @I10@ INDI
1 NAME Dev Jignesh /Mehta/
1 SEX M
1 BIRT
2 DATE 27 APR 1997
2 PLAC Vadodara, Gujarat, India
1 FAMC @F3@
0 @I11@ INDI
1 NAME Priya /Desai/
1 SEX F
1 BIRT
2 DATE 19 FEB 1977
2 PLAC Surat, Gujarat, India
1 FAMS @F4@
0 @I12@ INDI
1 NAME Anjali /Trivedi/
1 SEX F
1 BIRT
2 DATE 9 SEP 1995
2 PLAC Mumbai, Maharashtra, India
1 FAMS @F5@
0 @I13@ INDI
1 NAME Mihir Kalpesh /Patel/
1 SEX M
1 BIRT
2 DATE 12 NOV 2005
2 PLAC Ahmedabad, Gujarat, India
1 FAMC @F4@
0 @I14@ INDI
1 NAME Karan /Joshi/
1 SEX M
1 BIRT
2 DATE 8 AUG 1994
2 PLAC Mumbai, Maharashtra, India
1 FAMS @F6@
0 @I15@ INDI
1 NAME Vihaan Aarav /Patel/
1 SEX M
1 BIRT
2 DATE 14 APR 2021
2 PLAC Ahmedabad, Gujarat, India
1 FAMC @F5@
0 @I16@ INDI
1 NAME Aarya Aarav /Patel/
1 SEX F
1 BIRT
2 DATE 2 OCT 2023
2 PLAC Ahmedabad, Gujarat, India
1 FAMC @F5@
0 @F1@ FAM
1 HUSB @I1@
1 WIFE @I2@
1 CHIL @I3@
1 CHIL @I4@
1 CHIL @I5@
1 MARR
2 DATE 8 DEC 1962
2 PLAC Ahmedabad, Gujarat, India
0 @F2@ FAM
1 HUSB @I3@
1 WIFE @I6@
1 CHIL @I8@
1 CHIL @I9@
1 MARR
2 DATE 14 NOV 1992
2 PLAC Ahmedabad, Gujarat, India
0 @F3@ FAM
1 HUSB @I7@
1 WIFE @I4@
1 CHIL @I10@
1 MARR
2 DATE 6 FEB 1994
2 PLAC Vadodara, Gujarat, India
0 @F4@ FAM
1 HUSB @I5@
1 WIFE @I11@
1 CHIL @I13@
1 MARR
2 DATE 30 JAN 2003
2 PLAC Surat, Gujarat, India
0 @F5@ FAM
1 HUSB @I8@
1 WIFE @I12@
1 CHIL @I15@
1 CHIL @I16@
1 MARR
2 DATE 26 APR 2019
2 PLAC Ahmedabad, Gujarat, India
0 @F6@ FAM
1 HUSB @I14@
1 WIFE @I9@
1 MARR
2 DATE 11 DEC 2022
2 PLAC Mumbai, Maharashtra, India
0 TRLR
''';

void main() {
  test(
    'the demo sample file imports end to end without warnings',
    () async {
      final db = await createTestDatabase();
      try {
        // CRLF line endings, like the file that was pushed to the device.
        final bytes = utf8.encode(_sampleGedcom.replaceAll('\n', '\r\n'));
        final lines = GedcomDecoding.decodeLinesSync(bytes);
        final nodes = GedcomParser.parseLines(lines);
        final report = await GedcomImporter(db).importGedcom(
          nodes,
          AppConstants.defaultTreeId,
        );

        expect(report.people, 16);
        expect(report.families, 6);
        expect(report.childLinks, 9);
        expect(report.warnings, isEmpty);
      } finally {
        await db.close();
      }
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );
}
