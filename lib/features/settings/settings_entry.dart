import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// One persisted app setting as an [AsyncNotifier].
///
/// Subclasses describe only the storage shape — which preferences key, the
/// fallback when nothing is stored, and how to read/write the value — and get
/// the full behaviour in return:
///
///  * `build` loads the stored value (or the fallback);
///  * [set] persists first and only then updates the state, so a failed
///    write leaves the UI showing what is actually on disk instead of
///    silently diverging from it;
///  * [set] calls are serialized per entry, so rapid toggles cannot
///    interleave their writes;
///  * a corrupted or unknown stored value falls back to the default rather
///    than crashing.
///
/// The persisted string format is load-bearing: it must stay stable across
/// releases or users' settings reset. `settings_entry_test.dart` pins it.
abstract class SettingsEntry<T> extends AsyncNotifier<T> {
  SettingsEntry({required this.key, required this.fallback});

  /// The `SharedPreferences` key the value is stored under.
  final String key;

  /// The value used when nothing (or something unrecognizable) is stored.
  final T fallback;

  /// The value for the current state of [prefs], or [fallback].
  @protected
  Future<T> read(SharedPreferences prefs);

  /// Persists [value] under [key].
  @protected
  Future<void> write(SharedPreferences prefs, T value);

  /// Removes the stored value; the next [build] yields [fallback].
  @protected
  Future<void> remove(SharedPreferences prefs) => prefs.remove(key);

  @override
  Future<T> build() async {
    final prefs = await SharedPreferences.getInstance();
    return read(prefs);
  }

  Future<void>? _pendingWrite;

  /// The value to expose in the state once [value] is persisted.
  ///
  /// Defaults to [value]; entries whose storage shape differs from their
  /// value shape (an optional string cleared by whitespace, say) override
  /// this so the state always mirrors what is on disk.
  @protected
  T normalize(T value) => value;

  /// Persists [value] and exposes it once it is on disk.
  ///
  /// If the write fails the state is restored to the last persisted value
  /// and the error is rethrown (unawaited callers surface it through the
  /// global error boundary instead of failing silently).
  Future<void> set(T value) {
    final write = _writeSerialized(value);
    _pendingWrite = write;
    return write;
  }

  Future<void> _writeSerialized(T value) async {
    // Serialize writes per entry: a later value must not overtake an earlier
    // one on disk, whatever interleaving the event loop produces.
    final pending = _pendingWrite;
    if (pending != null) {
      try {
        await pending;
      } on Object {
        // The failed write already restored its own state and reported its
        // error to its caller; this write proceeds from what is on disk.
      }
    }
    final previous = state.value;
    try {
      final prefs = await SharedPreferences.getInstance();
      await write(prefs, value);
      state = AsyncData(normalize(value));
    } on Object catch (error, stackTrace) {
      // Keep the UI in sync with the disk, which still holds the previous
      // value. Without this, a failed write would leave the app showing (and
      // acting on) a setting that was never persisted.
      state = previous != null
          ? AsyncData(previous)
          : AsyncValue<T>.error(error, stackTrace);
      rethrow;
    }
  }
}

/// A setting stored as one of a fixed set of enum values.
///
/// [valuesByWire] maps the persisted string to each value; unknown strings
/// decode to [fallback]. Each enum must map to a distinct wire string.
class EnumSettingsEntry<T extends Enum> extends SettingsEntry<T> {
  EnumSettingsEntry({
    required super.key,
    required super.fallback,
    required Map<String, T> valuesByWire,
  }) : _valuesByWire = Map.unmodifiable(valuesByWire),
       _wireByValue = Map.unmodifiable({
         for (final entry in valuesByWire.entries) entry.value: entry.key,
       });

  final Map<String, T> _valuesByWire;
  final Map<T, String> _wireByValue;

  @override
  Future<T> read(SharedPreferences prefs) async {
    final stored = prefs.getString(key);
    if (stored == null) return fallback;
    return _valuesByWire[stored] ?? fallback;
  }

  @override
  Future<void> write(SharedPreferences prefs, T value) =>
      prefs.setString(key, _wireByValue[value]!);
}

/// A setting stored as a boolean.
class BoolSettingsEntry extends SettingsEntry<bool> {
  BoolSettingsEntry({required super.key, required super.fallback});

  @override
  Future<bool> read(SharedPreferences prefs) async =>
      prefs.getBool(key) ?? fallback;

  @override
  Future<void> write(SharedPreferences prefs, bool value) =>
      prefs.setBool(key, value);
}

/// A setting stored as an integer.
class IntSettingsEntry extends SettingsEntry<int> {
  IntSettingsEntry({required super.key, required super.fallback});

  @override
  Future<int> read(SharedPreferences prefs) async =>
      prefs.getInt(key) ?? fallback;

  @override
  Future<void> write(SharedPreferences prefs, int value) =>
      prefs.setInt(key, value);
}

/// A setting for an optional string, stored as a string or absent.
///
/// Writing null or whitespace clears the key, so `null` round-trips and the
/// state never carries a value that is not on disk.
class OptionalStringSettingsEntry extends SettingsEntry<String?> {
  OptionalStringSettingsEntry({required super.key, required super.fallback});

  @override
  Future<String?> read(SharedPreferences prefs) async => prefs.getString(key);

  @override
  Future<void> write(SharedPreferences prefs, String? value) async {
    if (value == null || value.trim().isEmpty) {
      await prefs.remove(key);
    } else {
      await prefs.setString(key, value);
    }
  }

  @override
  String? normalize(String? value) =>
      value == null || value.trim().isEmpty ? null : value;
}
