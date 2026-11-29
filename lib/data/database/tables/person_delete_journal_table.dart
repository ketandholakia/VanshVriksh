import 'package:drift/drift.dart';

import 'families_v2_table.dart';
import 'genealogy_persons_table.dart';

/// What a person delete changed outside the person row, so the delete can be
/// reverted losslessly.
///
/// `deletePerson` clears the person's partner slots and, when a family loses
/// its last partner, retires that family together with its child links.
/// Without a record, `restorePerson` could not rebuild any of it: a cleared
/// slot is indistinguishable from a spouse that was never recorded, and a
/// retired family from one deleted for other reasons. One row per affected
/// family captures exactly that:
///
/// * `partner_slot` is the slot the delete emptied — `husband` or `wife`, or
///   null when the person was not a partner in this family;
/// * `family_retired` records that the family itself was retired with the
///   delete;
/// * `child_link_ids` holds the soft-deleted link ids (comma-separated), so
///   only links retired by THIS delete come back on restore.
///
/// Both references CASCADE: journal rows are reconstructive metadata about
/// rows that no longer exist once a purge removes them, so they must not
/// outlive or block a purge.
class PersonDeleteJournal extends Table {
  TextColumn get id => text()();

  TextColumn get personId =>
      text().references(GenealogyPersons, #id, onDelete: KeyAction.cascade)();

  TextColumn get familyId =>
      text().references(FamiliesV2, #id, onDelete: KeyAction.cascade)();

  /// `husband` or `wife`; null when the person was not a partner here.
  TextColumn get partnerSlot => text().nullable()();

  BoolColumn get familyRetired =>
      boolean().withDefault(const Constant(false))();

  /// Comma-separated `family_children_v2` ids retired with this delete.
  TextColumn get childLinkIds => text().nullable()();

  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};

  /// A delete touches each family once.
  @override
  List<String> get customConstraints => ['UNIQUE(person_id, family_id)'];
}
