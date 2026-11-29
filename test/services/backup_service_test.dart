// End-to-end tests for [BackupService] against real files: backup creation,
// restore, the pre-restore safety snapshot, zip-slip refusal, the integrity
// check, and the in-process database reopen that follows a restore.
//
// The documents directory is redirected to a temp directory through the
// path_provider platform interface, so the service operates on throwaway
// files while everything else (real SQLite, real ZIPs, real crypto) runs
// exactly as in production.

import 'dart:io';

import 'package:archive/archive.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqlite3/sqlite3.dart' as sql;

import 'package:vanshvriksh/data/database/app_database.dart';
import 'package:vanshvriksh/data/providers/backup_service_provider.dart';
import 'package:vanshvriksh/data/providers/database_provider.dart';
import 'package:vanshvriksh/services/backup_container.dart';
import 'package:vanshvriksh/services/backup_service.dart';

class _FakePathProvider extends PathProviderPlatform {
  _FakePathProvider(this.documentsPath);

  final String documentsPath;

  @override
  Future<String?> getApplicationDocumentsPath() async => documentsPath;
}

void main() {
  late Directory tempRoot;
  late String appDirPath;
  late String dbPath;

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp('vanshvriksh_backup');
    appDirPath = p.join(tempRoot.path, 'appdocs');
    await Directory(appDirPath).create(recursive: true);
    dbPath = p.join(appDirPath, BackupService.databaseFileName);
    PathProviderPlatform.instance = _FakePathProvider(appDirPath);
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  tearDown(() async {
    try {
      await tempRoot.delete(recursive: true);
    } catch (_) {
      // Windows can briefly hold handles to files a just-closed connection
      // touched; the OS temp cleaner removes the directory eventually.
    }
  });

  /// Opens (creating if necessary) the database file, runs [action], closes.
  Future<void> useDatabase(Future<void> Function(AppDatabase db) action) async {
    final db = AppDatabase.forTesting(NativeDatabase(File(dbPath)));
    try {
      await action(db);
    } finally {
      await db.close();
    }
  }

  Future<void> insertPerson(AppDatabase db, String name) async {
    final now = DateTime.now();
    await db
        .into(db.familyTrees)
        .insert(
          FamilyTreesCompanion.insert(
            id: 'tree-$name',
            treeName: 'Tree of $name',
            createdAt: now,
            updatedAt: now,
          ),
        );
    await db
        .into(db.genealogyPersons)
        .insert(
          GenealogyPersonsCompanion.insert(
            id: 'person-$name',
            firstName: name,
            gender: 'unknown',
            treeId: 'tree-$name',
            uuid: 'uuid-$name',
          ),
        );
  }

  Future<void> seedPerson(String name) =>
      useDatabase((db) => insertPerson(db, name));

  List<String> personNames() {
    final db = sql.sqlite3.open(dbPath, mode: sql.OpenMode.readOnly);
    try {
      return db
          .select(
            'SELECT first_name FROM genealogy_persons ORDER BY first_name',
          )
          .map((row) => row.values.first! as String)
          .toList();
    } finally {
      db.close();
    }
  }

  /// Builds a ZIP file in the temp root from raw [entries].
  File buildZip(String fileName, Map<String, List<int>> entries) {
    final archive = Archive();
    entries.forEach((name, content) {
      archive.addFile(ArchiveFile.bytes(name, content));
    });
    final file = File(p.join(tempRoot.path, fileName));
    file.writeAsBytesSync(ZipEncoder().encode(archive));
    return file;
  }

  group('createBackup', () {
    test('writes a zip with the database into the backups folder', () async {
      await seedPerson('Asha');

      final backup = await BackupService().createBackup();

      expect(p.extension(backup.path), '.zip');
      expect(p.basename(p.dirname(backup.path)), 'backups');

      final archive = ZipDecoder().decodeBytes(await backup.readAsBytes());
      expect(
        archive.files.map((file) => file.name),
        contains(BackupService.databaseFileName),
      );

      final last = await BackupService().getLastBackup();
      expect(last, isNotNull);
      expect(last!.location, 'local');
      expect(last.encrypted, isFalse);
    });

    test('encrypts the backup and removes the plaintext zip', () async {
      await seedPerson('Asha');

      final encrypted = await BackupService().createBackup(
        password: 'correct horse',
      );

      expect(p.extension(encrypted.path), '.enc');
      final bytes = await encrypted.readAsBytes();
      expect(BackupContainerCodec.hasMagic(bytes), isTrue);

      // The password protects nothing if the plaintext zip survives.
      final plaintext = File(encrypted.path.replaceAll('.enc', '.zip'));
      expect(await plaintext.exists(), isFalse);

      // And the container must decrypt back into a valid backup archive.
      final archive = ZipDecoder().decodeBytes(
        BackupContainerCodec.decrypt(bytes, 'correct horse'),
      );
      expect(
        archive.files.any(
          (file) => file.name == BackupService.databaseFileName,
        ),
        isTrue,
      );
    });

    test('refuses to back up when the database file is missing', () async {
      // The documents directory exists but no database was ever created.
      expect(
        BackupService().createBackup(),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains('Database file not found'),
          ),
        ),
      );
    });
  });

  group('restoreBackup', () {
    test('replaces the live database with the backup contents', () async {
      await seedPerson('Asha');
      final service = BackupService();
      final backup = await service.createBackup();

      // Diverge the live database after the backup was taken.
      await seedPerson('Ravi');
      expect(personNames(), ['Asha', 'Ravi']);

      await service.restoreBackup(backup);

      expect(personNames(), ['Asha']);
    });

    test(
      'snapshots the pre-restore state and cleans the staging directory',
      () async {
        await seedPerson('Asha');
        final service = BackupService();
        final backup = await service.createBackup();
        await seedPerson('Ravi');

        await service.restoreBackup(backup);

        final backupsDir = Directory(p.join(appDirPath, 'backups'));
        final entries = backupsDir
            .listSync()
            .map((entity) => p.basename(entity.path))
            .toList();

        // The pre-restore snapshot survives...
        expect(
          entries.any((name) => name.startsWith('vanshvriksh_pre_restore')),
          isTrue,
        );
        // ...and no restore staging directory is left behind.
        expect(
          entries.any((name) => name.startsWith('restore_staging')),
          isFalse,
        );

        // The snapshot holds the diverged pre-restore state, so it is a real
        // safety net rather than an empty file.
        final snapshotName = entries.firstWhere(
          (name) => name.startsWith('vanshvriksh_pre_restore'),
        );
        final snapshotArchive = ZipDecoder().decodeBytes(
          await File(p.join(backupsDir.path, snapshotName)).readAsBytes(),
        );
        final snapshotDb = snapshotArchive.files.firstWhere(
          (file) => file.name == BackupService.databaseFileName,
        );
        final extracted = File(p.join(tempRoot.path, 'snapshot.db'))
          ..writeAsBytesSync(snapshotDb.content as List<int>);
        final snapshotDbHandle = sql.sqlite3.open(extracted.path);
        try {
          final count =
              snapshotDbHandle
                      .select('SELECT COUNT(*) FROM genealogy_persons')
                      .first
                      .values
                      .first!
                  as int;
          expect(count, 2);
        } finally {
          snapshotDbHandle.close();
        }
      },
    );

    test('rejects an archive without a database entry', () async {
      await seedPerson('Asha');

      final foreign = buildZip('foreign.zip', {
        'profile_photos/x.jpg': [1, 2, 3],
      });

      await expectLater(
        BackupService().restoreBackup(foreign),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains('Database not found'),
          ),
        ),
      );
      expect(personNames(), ['Asha']);
    });

    test(
      'refuses a zip-slip entry without touching anything outside',
      () async {
        await seedPerson('Asha');
        final liveBytes = await File(dbPath).readAsBytes();

        final evil = buildZip('evil.zip', {
          BackupService.databaseFileName: liveBytes,
          '../evil.txt': [0x65, 0x76, 0x69, 0x6c],
        });

        await expectLater(
          BackupService().restoreBackup(evil),
          throwsFormatException,
        );
        expect(File(p.join(tempRoot.path, 'evil.txt')).existsSync(), isFalse);
        expect(personNames(), ['Asha']);
      },
    );

    test('refuses a backup whose database fails the integrity check', () async {
      await seedPerson('Asha');

      // Recognisable garbage: a file SQLite cannot mistake for a database.
      final corrupt = buildZip('corrupt.zip', {
        BackupService.databaseFileName: List<int>.filled(4096, 0x5a),
      });

      await expectLater(
        BackupService().restoreBackup(corrupt),
        throwsA(anything),
      );
      expect(personNames(), ['Asha']);
    });

    test('restores an encrypted backup only with its password', () async {
      await seedPerson('Asha');
      final service = BackupService();
      final backup = await service.createBackup(password: 'correct horse');
      await seedPerson('Ravi');

      await expectLater(
        service.restoreBackup(backup, password: 'wrong'),
        throwsStateError,
      );
      expect(personNames(), ['Asha', 'Ravi']);

      await service.restoreBackup(backup, password: 'correct horse');
      expect(personNames(), ['Asha']);
    });

    test(
      'closes the injected live connection before replacing the file',
      () async {
        await seedPerson('Asha');
        final backup = await BackupService().createBackup();

        // The live connection holds the database open and carries diverged
        // state, like the app does while the user is on the backup page.
        final live = AppDatabase.forTesting(NativeDatabase(File(dbPath)));
        await insertPerson(live, 'Ravi');
        expect(personNames(), ['Asha', 'Ravi']);

        await BackupService(database: live).restoreBackup(backup);

        // The service must have closed the connection before replacing the
        // file: any further use of it has to fail.
        await expectLater(live.customStatement('SELECT 1'), throwsStateError);
        expect(personNames(), ['Asha']);
      },
    );
  });

  group('reopenDatabaseAfterRestore', () {
    test(
      'rebuilds providers over a fresh connection to the restored file',
      () async {
        await seedPerson('Asha');
        final service = BackupService();
        final backup = await service.createBackup();
        await seedPerson('Ravi');
        expect(personNames(), ['Asha', 'Ravi']);

        // A real container over the real provider wiring: `databaseProvider`
        // resolves the documents directory through the faked platform
        // interface, exactly like the app.
        final container = ProviderContainer();
        addTearDown(container.dispose);

        final original = container.read(databaseProvider);
        // Open the connection so it really holds the diverged file.
        await original.customStatement('SELECT 1');

        await BackupService(database: original).restoreBackup(backup);

        await reopenDatabaseAfterRestore(container);

        final reopened = container.read(databaseProvider);
        expect(identical(reopened, original), isFalse);

        final rows = await reopened
            .customSelect(
              'SELECT first_name FROM genealogy_persons ORDER BY first_name',
            )
            .get();
        expect(rows.map((row) => row.read<String>('first_name')), ['Asha']);
      },
    );
  });
}
