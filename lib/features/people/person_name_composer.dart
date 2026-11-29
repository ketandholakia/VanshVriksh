import '../../core/extensions/genealogy_person_extensions.dart';
import '../../data/database/app_database.dart';

/// The full-name composition rules of the person form.
///
/// The form composes the full name from the name parts (first, middle, birth
/// surname) until the user edits the full-name field directly; from then on
/// their text wins ("manual override") until they reset it. This class owns
/// that decision and the override flag so it can be unit-tested away from
/// the TextEditingControllers; the widget stays responsible for reading and
/// writing the actual fields.
class PersonNameComposer {
  bool _manuallyEdited = false;

  /// Whether the user's own full-name text overrides the composed parts.
  bool get manuallyEdited => _manuallyEdited;

  /// Sets the override flag directly, for loading a stored person whose
  /// recorded full name differs from its composed parts.
  void setManuallyEdited(bool value) => _manuallyEdited = value;

  /// The name parts joined, or null when every part is blank (nothing to
  /// compose — the field should be left alone rather than emptied).
  static String? composeFullName({
    required String firstName,
    String? middleName,
    String? birthSurname,
  }) {
    final parts = <String>[
      firstName.trim(),
      middleName?.trim() ?? '',
      birthSurname?.trim() ?? '',
    ].where((part) => part.isNotEmpty).toList();

    if (parts.isEmpty) return null;
    return parts.join(' ');
  }

  /// Whether [fullName] equals what the parts compose to. With no composable
  /// parts, only an effectively empty full name matches.
  static bool matchesComposed(
    String fullName, {
    required String firstName,
    String? middleName,
    String? birthSurname,
  }) {
    final composed = composeFullName(
      firstName: firstName,
      middleName: middleName,
      birthSurname: birthSurname,
    );
    if (composed == null) return fullName.trim().isEmpty;
    return composed == fullName.trim();
  }

  /// Decides what the full-name field should show after the parts changed.
  ///
  /// Returns the new field text, or null to leave the field untouched: the
  /// override is active (unless [force]), or nothing composes, or the field
  /// already shows the composed value. Clearing the override as part of a
  /// forced re-sync also happens here.
  String? onPartsChanged({
    required String currentFullName,
    required String firstName,
    String? middleName,
    String? birthSurname,
    bool force = false,
  }) {
    if (_manuallyEdited && !force) return null;

    final composed = composeFullName(
      firstName: firstName,
      middleName: middleName,
      birthSurname: birthSurname,
    );
    if (composed == null) return null;

    final current = currentFullName.trim();
    if (!force && current == composed) return null;

    _manuallyEdited = false;
    return composed;
  }

  /// Records a direct edit of the full-name field. An emptied field or one
  /// matching the composed parts releases the override; anything else
  /// establishes it.
  void onFullNameEdited({
    required String currentFullName,
    required String firstName,
    String? middleName,
    String? birthSurname,
  }) {
    final composed = composeFullName(
      firstName: firstName,
      middleName: middleName,
      birthSurname: birthSurname,
    );
    final current = currentFullName.trim();

    if (current.isEmpty || composed == current) {
      _manuallyEdited = false;
      return;
    }
    _manuallyEdited = true;
  }

  /// Clears the override. Returns whether anything changed (there was an
  /// override to clear); callers re-sync the field from the parts then.
  bool resetOverride() {
    if (!_manuallyEdited) return false;
    _manuallyEdited = false;
    return true;
  }

  /// A first-name suggestion for a relative: the recorded first name, or the
  /// first word of their full name.
  static String? suggestFirstName(GenealogyPerson person) {
    final firstName = person.firstName.trim();
    if (firstName.isNotEmpty) return firstName;

    final parts = splitName(person.fullName);
    if (parts.isEmpty) return null;
    return parts.first;
  }

  /// A surname suggestion for a relative: the recorded last name, or the
  /// last word of their full name (the single word itself, if that is all
  /// there is).
  static String? suggestLastName(GenealogyPerson person) {
    final lastName = person.lastName?.trim();
    if (lastName != null && lastName.isNotEmpty) return lastName;

    final parts = splitName(person.fullName);
    if (parts.isEmpty) return null;
    return parts.length == 1 ? parts.first : parts.last;
  }

  static List<String> splitName(String fullName) {
    return fullName
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .toList();
  }
}
