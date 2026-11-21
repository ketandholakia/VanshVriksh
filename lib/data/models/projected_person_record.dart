import 'package:drift/drift.dart';

import '../database/app_database.dart';
import 'person_lifespan_policy.dart';
import 'person_projection.dart';
import 'tree_visibility_scope.dart';

/// Compatibility row for legacy chart consumers. Carries read-only provenance
/// through copyWith and rejects Drift conversion in non-editor projections.
final class ProjectedPersonRecord extends GenealogyPerson {
  ProjectedPersonRecord(
    GenealogyPerson value, {
    required this.scope,
    required this.isRedacted,
    required this.assessment,
  }) : super(
         id: value.id,
         firstName: value.firstName,
         middleName: value.middleName,
         lastName: value.lastName,
         birthSurname: value.birthSurname,
         marriedSurname: value.marriedSurname,
         suffix: value.suffix,
         prefix: value.prefix,
         nickname: value.nickname,
         displayNameFormat: value.displayNameFormat,
         customDisplayName: value.customDisplayName,
         gender: value.gender,
         birthDate: value.birthDate,
         birthDateQualifier: value.birthDateQualifier,
         birthPlace: value.birthPlace,
         birthPlaceLat: value.birthPlaceLat,
         birthPlaceLng: value.birthPlaceLng,
         deathDate: value.deathDate,
         deathDateQualifier: value.deathDateQualifier,
         deathPlace: value.deathPlace,
         deathPlaceLat: value.deathPlaceLat,
         deathPlaceLng: value.deathPlaceLng,
         currentPlace: value.currentPlace,
         isLiving: value.isLiving,
         profilePhotoPath: value.profilePhotoPath,
         biography: value.biography,
         notes: value.notes,
         occupation: value.occupation,
         religion: value.religion,
         ethnicity: value.ethnicity,
         medicalNotes: value.medicalNotes,
         isPrivate: value.isPrivate,
         privacyLevel: value.privacyLevel,
         treeId: value.treeId,
         uuid: value.uuid,
         isDeleted: value.isDeleted,
         createdAt: value.createdAt,
         updatedAt: value.updatedAt,
         mergedIntoId: value.mergedIntoId,
       ) {
    attachLifespanAssessment(this, assessment);
  }

  final TreeVisibilityScope scope;
  final bool isRedacted;
  final LifespanAssessment assessment;
  void requireWritable() {
    requireEditorScope(scope);
    if (isRedacted) throw ReadOnlyProjectionException();
  }

  @override
  GenealogyPersonsCompanion toCompanion(bool nullToAbsent) {
    requireWritable();
    // Never persist the normalized heuristic as an explicit deceased flag.
    return super
        .toCompanion(nullToAbsent)
        .copyWith(isLiving: Value(!assessment.hasRecordedDeathEvidence));
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    requireWritable();
    return toCompanion(nullToAbsent).toColumns(nullToAbsent);
  }

  @override
  GenealogyPerson copyWith({
    String? id,
    String? firstName,
    Value<String?> middleName = const Value.absent(),
    Value<String?> lastName = const Value.absent(),
    Value<String?> birthSurname = const Value.absent(),
    Value<String?> marriedSurname = const Value.absent(),
    Value<String?> suffix = const Value.absent(),
    Value<String?> prefix = const Value.absent(),
    Value<String?> nickname = const Value.absent(),
    String? displayNameFormat,
    Value<String?> customDisplayName = const Value.absent(),
    String? gender,
    Value<DateTime?> birthDate = const Value.absent(),
    Value<String?> birthDateQualifier = const Value.absent(),
    Value<String?> birthPlace = const Value.absent(),
    Value<double?> birthPlaceLat = const Value.absent(),
    Value<double?> birthPlaceLng = const Value.absent(),
    Value<DateTime?> deathDate = const Value.absent(),
    Value<String?> deathDateQualifier = const Value.absent(),
    Value<String?> deathPlace = const Value.absent(),
    Value<double?> deathPlaceLat = const Value.absent(),
    Value<double?> deathPlaceLng = const Value.absent(),
    Value<String?> currentPlace = const Value.absent(),
    bool? isLiving,
    Value<String?> profilePhotoPath = const Value.absent(),
    Value<String?> biography = const Value.absent(),
    Value<String?> notes = const Value.absent(),
    Value<String?> occupation = const Value.absent(),
    Value<String?> religion = const Value.absent(),
    Value<String?> ethnicity = const Value.absent(),
    Value<String?> medicalNotes = const Value.absent(),
    bool? isPrivate,
    int? privacyLevel,
    String? treeId,
    String? uuid,
    bool? isDeleted,
    DateTime? createdAt,
    DateTime? updatedAt,
    Value<String?> mergedIntoId = const Value.absent(),
  }) => ProjectedPersonRecord(
    super.copyWith(
      id: id,
      firstName: firstName,
      middleName: middleName,
      lastName: lastName,
      birthSurname: birthSurname,
      marriedSurname: marriedSurname,
      suffix: suffix,
      prefix: prefix,
      nickname: nickname,
      displayNameFormat: displayNameFormat,
      customDisplayName: customDisplayName,
      gender: gender,
      birthDate: birthDate,
      birthDateQualifier: birthDateQualifier,
      birthPlace: birthPlace,
      birthPlaceLat: birthPlaceLat,
      birthPlaceLng: birthPlaceLng,
      deathDate: deathDate,
      deathDateQualifier: deathDateQualifier,
      deathPlace: deathPlace,
      deathPlaceLat: deathPlaceLat,
      deathPlaceLng: deathPlaceLng,
      currentPlace: currentPlace,
      isLiving: isLiving,
      profilePhotoPath: profilePhotoPath,
      biography: biography,
      notes: notes,
      occupation: occupation,
      religion: religion,
      ethnicity: ethnicity,
      medicalNotes: medicalNotes,
      isPrivate: isPrivate,
      privacyLevel: privacyLevel,
      treeId: treeId,
      uuid: uuid,
      isDeleted: isDeleted,
      createdAt: createdAt,
      updatedAt: updatedAt,
      mergedIntoId: mergedIntoId,
    ),
    scope: scope,
    isRedacted: isRedacted,
    assessment: assessment,
  );

  @override
  GenealogyPerson copyWithCompanion(GenealogyPersonsCompanion data) =>
      ProjectedPersonRecord(
        super.copyWithCompanion(data),
        scope: scope,
        isRedacted: isRedacted,
        assessment: assessment,
      );
}
