/// Web stub for `verifyBackupDatabase`.
///
/// The web platform has no native sqlite3 bindings, and the file-based
/// backup/restore flow cannot run there in the first place. The stub keeps
/// `BackupService` compilable for the web target and fails loudly if the
/// verification is ever reached.
void verifyBackupDatabase(String path) {
  throw UnsupportedError(
    'Backup database verification requires native SQLite.',
  );
}
