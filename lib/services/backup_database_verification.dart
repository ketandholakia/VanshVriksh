import 'package:sqlite3/sqlite3.dart' as sql;

/// Opens the restored database file read-only and runs SQLite's integrity
/// check, so a corrupt backup fails before the live data is overwritten.
///
/// This lives in its own library behind a conditional import (see
/// `backup_service.dart`): it is the only part of the backup flow that needs
/// the native sqlite3 bindings, and importing them unconditionally breaks the
/// web build, where `dart:ffi` cannot compile.
void verifyBackupDatabase(String path) {
  final db = sql.sqlite3.open(path, mode: sql.OpenMode.readOnly);
  try {
    final rows = db.select('PRAGMA integrity_check');
    final status = rows.isEmpty
        ? ''
        : (rows.first.values.first?.toString() ?? '');
    if (status != 'ok') {
      throw Exception(
        'The backup database failed the integrity check ($status). '
        'The live data was not modified.',
      );
    }
  } finally {
    db.close();
  }
}
