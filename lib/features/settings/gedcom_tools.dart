import '../../core/utils/user_error_message.dart';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/constants/app_constants.dart';
import '../../data/providers/database_provider.dart';
import '../gedcom/gedcom_exporter.dart';
import '../gedcom/gedcom_import_providers.dart';
import '../gedcom/gedcom_importer.dart';

/// The GEDCOM 5.5.1 import/export tiles and the flows behind them.
class GedcomToolsSection extends ConsumerWidget {
  const GedcomToolsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Import / Export',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.file_upload_outlined),
                title: const Text('Import GEDCOM 5.5.1'),
                subtitle: const Text(
                  'Import genealogy records from a .ged file.',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => importGedcom(context, ref),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.file_download_outlined),
                title: const Text('Export GEDCOM 5.5.1'),
                subtitle: const Text('Export your family tree as a .ged file.'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => exportGedcom(context, ref),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Exports the default tree to a dated `.ged` file in the exports directory
/// and hands it to the system share sheet.
Future<void> exportGedcom(BuildContext context, WidgetRef ref) async {
  try {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(child: CircularProgressIndicator()),
    );

    final db = ref.read(databaseProvider);
    final gedcom = await GedcomExporter().exportTree(
      db,
      AppConstants.defaultTreeId,
    );

    final docs = await getApplicationDocumentsDirectory();
    final exportDir = Directory(p.join(docs.path, 'exports'));
    if (!await exportDir.exists()) {
      await exportDir.create(recursive: true);
    }
    final now = DateTime.now();
    final fileName =
        'vanshvriksh_export_${now.year}_${_two(now.month)}_${_two(now.day)}.ged';
    final file = File(p.join(exportDir.path, fileName));
    await file.writeAsString(gedcom, flush: true);

    if (!context.mounted) return;
    Navigator.of(context).pop();

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Export created: ${file.path}')));

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        text: 'VanshVriksh family tree export (GEDCOM 5.5.1)',
      ),
    );
  } catch (e) {
    if (context.mounted) Navigator.of(context).pop();
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to export GEDCOM. ${userErrorMessage(e)}'),
        ),
      );
    }
  }
}

String _two(int value) => value.toString().padLeft(2, '0');

/// Picks a `.ged` file, imports it transactionally, and reports the outcome —
/// including a details dialog when the import produced warnings.
Future<void> importGedcom(BuildContext context, WidgetRef ref) async {
  try {
    final result = await FilePicker.platform.pickFiles(type: FileType.any);
    if (result != null && result.files.single.path != null) {
      if (!context.mounted) return;
      final file = File(result.files.single.path!);
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const Center(child: CircularProgressIndicator()),
      );
      await ref
          .read(gedcomImportProvider.notifier)
          .importGedcomFile(file, AppConstants.defaultTreeId);
      final importResult =
          ref.read(gedcomImportProvider).value ??
          const GedcomImportResult(people: 0, families: 0, childLinks: 0);
      if (context.mounted) Navigator.of(context).pop();
      if (context.mounted) {
        final summary = StringBuffer(
          'Imported ${importResult.people} people and ${importResult.families} '
          'families, ${importResult.childLinks} child links, ${importResult.sources} sources, and ${importResult.notes} notes. '
          '${importResult.duplicateMarkers} duplicate pairs need review.',
        );
        if (importResult.hasWarnings) {
          summary.write(
            ' ${importResult.quarantinedCyclicEdges.length} cyclic links quarantined; '
            '${importResult.chronologyWarnings.length} chronology warnings; '
            '${importResult.unsafeMergeCandidates.length} unsafe merge candidates; '
            '${importResult.warnings.length} parser/reference warnings.',
          );
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(summary.toString()),
            action: importResult.hasWarnings
                ? SnackBarAction(
                    label: 'Details',
                    onPressed: () {
                      showDialog<void>(
                        context: context,
                        builder: (dialogContext) => AlertDialog(
                          title: const Text('GEDCOM import warnings'),
                          content: SingleChildScrollView(
                            child: Text(
                              [
                                ...importResult.warnings,
                                ...importResult.quarantinedCyclicEdges.map(
                                  (e) =>
                                      'Quarantined ${e.familyId} → ${e.childId}: ${e.reason}',
                                ),
                                ...importResult.chronologyWarnings.map(
                                  (w) => '${w.code}: ${w.message}',
                                ),
                                ...importResult.unsafeMergeCandidates.map(
                                  (m) =>
                                      'Merge blocked: ancestry connects ${m.firstId} and ${m.secondId}',
                                ),
                              ].join('\n'),
                            ),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () =>
                                  Navigator.of(dialogContext).pop(),
                              child: const Text('Close'),
                            ),
                          ],
                        ),
                      );
                    },
                  )
                : null,
          ),
        );
      }
    }
  } catch (e) {
    if (context.mounted) Navigator.of(context).pop();
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to import GEDCOM. ${userErrorMessage(e)}'),
        ),
      );
    }
  }
}
