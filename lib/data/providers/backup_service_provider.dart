import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/backup_service.dart';
import 'database_provider.dart';
import 'family_tree_repository_provider.dart';

final backupServiceProvider = Provider<BackupService>((ref) {
  // The live connection lets the service checkpoint the WAL before the
  // database file is copied (backup) and close the connection before the
  // file is replaced (restore).
  return BackupService(database: ref.watch(databaseProvider));
});

/// Reopens the database after [BackupService.restoreBackup] replaced its
/// file on disk.
///
/// The restore closes the old connection while swapping the files. Invalidating
/// [databaseProvider] disposes that connection (closing it a second time is
/// harmless — drift's close is idempotent) and marks every repository, service
/// and graph provider that watches it for rebuild, so nothing keeps serving
/// the pre-restore database. The eager query then opens the restored file and
/// runs its migrations here, inside the restore flow, instead of failing later
/// on an unrelated screen; `ensureDefaultTree` re-establishes the startup
/// invariant for restored databases that predate it.
Future<void> reopenDatabaseAfterRestore(ProviderContainer container) async {
  container.invalidate(databaseProvider);
  final database = container.read(databaseProvider);
  await database.customSelect('SELECT 1').get();
  await container.read(familyTreeRepositoryProvider).ensureDefaultTree();
}
