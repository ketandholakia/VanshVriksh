import 'dart:convert';
import 'dart:io';

/// Decodes GEDCOM bytes to lines, honouring the encodings real-world files
/// actually use.
///
/// Detection order:
///  1. Byte-order marks: UTF-8, UTF-16 LE/BE.
///  2. The `HEAD → CHAR` record: `UTF-8`, `UNICODE`, `ANSEL`, `ANSI`,
///     `IBMPC`, `ASCII`, `ISO-8859-1`, `LATIN1` and variants.
///  3. Otherwise: UTF-8 if the bytes are valid UTF-8, else Latin-1 (which
///     never fails).
///
/// ANSEL maps spacing letters and reorders prefix diacritics to Unicode.
class GedcomDecoding {
  static List<String> decodeLinesSync(List<int> bytes) {
    final decoded = decodeToString(bytes);
    return const LineSplitter().convert(decoded.text);
  }

  static Future<List<String>> decodeLines(File file) async {
    final bytes = await file.readAsBytes();
    return decodeLinesSync(bytes);
  }

  /// Decodes [bytes] and reports which encoding won.
  static ({String text, String encoding}) decodeToString(List<int> bytes) {
    if (bytes.length >= 3 &&
        bytes[0] == 0xEF &&
        bytes[1] == 0xBB &&
        bytes[2] == 0xBF) {
      return (
        text: utf8.decode(bytes.sublist(3), allowMalformed: true),
        encoding: 'UTF-8 (BOM)',
      );
    }
    if (bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE) {
      return (
        text: _decodeUtf16(bytes.sublist(2), littleEndian: true),
        encoding: 'UTF-16LE (BOM)',
      );
    }
    if (bytes.length >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF) {
      return (
        text: _decodeUtf16(bytes.sublist(2), littleEndian: false),
        encoding: 'UTF-16BE (BOM)',
      );
    }

    if (bytes.length >= 4 && (bytes[0] == 0 || bytes[1] == 0)) {
      final le = bytes[1] == 0;
      return (
        text: _decodeUtf16(bytes, littleEndian: le),
        encoding: le ? 'UTF-16LE' : 'UTF-16BE',
      );
    }
    // Latin-1 maps every byte to one code unit, so it is a lossless probe
    // for reading the CHAR line.
    final latin1Probe = latin1.decode(bytes);

    final declared = _declaredEncoding(latin1Probe);
    if (declared != null) {
      switch (declared) {
        case 'UTF-8':
        case 'UNICODE':
          return (
            text: utf8.decode(bytes, allowMalformed: true),
            encoding: 'UTF-8 (CHAR)',
          );
        case 'ANSEL':
          return (text: _decodeAnsel(bytes), encoding: declared);
        case 'ANSI':
        case 'IBMPC':
        case 'ASCII':
        case 'ISO-8859-1':
        case 'LATIN1':
          return (text: latin1Probe, encoding: declared);
      }
    }

    try {
      final strict = utf8.decode(bytes);
      return (text: strict, encoding: 'UTF-8');
    } on FormatException {
      return (text: latin1Probe, encoding: 'Latin-1 (fallback)');
    }
  }

  /// The value of the `CHAR` line in the header, normalised, or null.
  static String? _declaredEncoding(String latin1Text) {
    for (final rawLine in const LineSplitter().convert(latin1Text)) {
      final line = rawLine.trim();
      // Matches both `1 CHAR UTF-8` and `1 CHAR <xref> CHAR UTF-8` shapes.
      final match = RegExp(
        r'^\d+\s+(?:@\S+@\s+)?CHAR\s+(.+)$',
        caseSensitive: false,
      ).firstMatch(line);
      if (match == null) continue;

      final value = match.group(1)!.trim().toUpperCase();
      if (value.contains('ANSEL')) return 'ANSEL';
      if (value.contains('UTF-8') || value.contains('UTF8')) return 'UTF-8';
      if (value.contains('UNICODE')) return 'UNICODE';
      if (value.contains('IBM')) return 'IBMPC';
      if (value.contains('8859') || value.contains('LATIN')) return 'LATIN1';
      if (value.contains('ANSI')) return 'ANSI';
      if (value.contains('ASCII')) return 'ASCII';
      return value;
    }
    return null;
  }

  /// Dart strings are UTF-16 internally, so the code units map directly.
  static String _decodeUtf16(List<int> bytes, {required bool littleEndian}) {
    final units = <int>[];
    for (var i = 0; i + 1 < bytes.length; i += 2) {
      units.add(
        littleEndian
            ? bytes[i] | (bytes[i + 1] << 8)
            : (bytes[i] << 8) | bytes[i + 1],
      );
    }
    if (bytes.length.isOdd) units.add(0xfffd);
    return String.fromCharCodes(units);
  }

  // Library of Congress Extended Latin (ANSEL) code table. Prefix combining
  // marks become Unicode suffix marks; undefined high bytes become U+FFFD.
  static String _decodeAnsel(List<int> bytes) {
    const spacing = <int, int>{
      0x88: 0x98,
      0x89: 0x9c,
      0x8d: 0x200d,
      0x8e: 0x200c,
      0xa1: 0x141,
      0xa2: 0xd8,
      0xa3: 0x110,
      0xa4: 0xde,
      0xa5: 0xc6,
      0xa6: 0x152,
      0xa7: 0x2b9,
      0xa8: 0xb7,
      0xa9: 0x266d,
      0xaa: 0xae,
      0xab: 0xb1,
      0xac: 0x1a0,
      0xad: 0x1af,
      0xae: 0x2bc,
      0xb0: 0x2bb,
      0xb1: 0x142,
      0xb2: 0xf8,
      0xb3: 0x111,
      0xb4: 0xfe,
      0xb5: 0xe6,
      0xb6: 0x153,
      0xb7: 0x2ba,
      0xb8: 0x131,
      0xb9: 0xa3,
      0xba: 0xf0,
      0xbc: 0x1a1,
      0xbd: 0x1b0,
      0xc0: 0xb0,
      0xc1: 0x2113,
      0xc2: 0x2117,
      0xc3: 0xa9,
      0xc4: 0x266f,
      0xc5: 0xbf,
      0xc6: 0xa1,
      0xc7: 0xdf,
      0xc8: 0x20ac,
    };
    const marks = <int, int>{
      0xe0: 0x309,
      0xe1: 0x300,
      0xe2: 0x301,
      0xe3: 0x302,
      0xe4: 0x303,
      0xe5: 0x304,
      0xe6: 0x306,
      0xe7: 0x307,
      0xe8: 0x308,
      0xe9: 0x30c,
      0xea: 0x30a,
      0xeb: 0x361,
      0xec: 0x361,
      0xed: 0x315,
      0xee: 0x30b,
      0xef: 0x310,
      0xf0: 0x327,
      0xf1: 0x328,
      0xf2: 0x323,
      0xf3: 0x324,
      0xf4: 0x325,
      0xf5: 0x333,
      0xf6: 0x332,
      0xf7: 0x326,
      0xf8: 0x31c,
      0xf9: 0x32e,
      0xfa: 0x360,
      0xfb: 0x360,
      0xfe: 0x313,
    };
    final output = <int>[], pending = <int>[];
    for (final byte in bytes) {
      // Right halves are represented by the spanning mark already emitted
      // after the first base character (LOC mapping notes 1 and 2).
      if (byte == 0xec || byte == 0xfb) continue;
      if (marks.containsKey(byte)) {
        pending.add(marks[byte]!);
        continue;
      }
      output.add(byte < 128 ? byte : spacing[byte] ?? 0xfffd);
      output.addAll(pending);
      pending.clear();
    }
    if (pending.isNotEmpty) {
      output.add(0xfffd);
      output.addAll(pending);
    }
    return String.fromCharCodes(output);
  }
}
