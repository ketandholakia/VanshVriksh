import 'dart:io';

import 'gedcom_decoder.dart';

class GedcomNode {
  GedcomNode({required this.level, this.id, required this.tag, this.value});

  final int level;
  final String? id;
  final String tag;
  String? value;
  final List<GedcomNode> children = [];

  GedcomNode? getChild(String tag) {
    for (final child in children) {
      if (child.tag == tag) return child;
    }
    return null;
  }

  List<GedcomNode> getChildren(String tag) {
    return children.where((child) => child.tag == tag).toList();
  }
}

class GedcomParser {
  static Future<List<GedcomNode>> parseFile(File file) async {
    final lines = await GedcomDecoding.decodeLines(file);
    return parseLines(lines);
  }

  static List<GedcomNode> parseLines(List<String> lines) {
    final rootNodes = <GedcomNode>[];
    final stack = <GedcomNode>[];

    for (var line in lines) {
      line = line.replaceFirst(RegExp(r'^\uFEFF'), '').trimLeft();
      if (line.isEmpty) continue;

      final match = RegExp(
        r'^(\d+)\s+(?:(@[^@\s]+@)\s+)?([A-Za-z_][A-Za-z_0-9]*)(?:[ \t](.*))?$',
      ).firstMatch(line);
      if (match == null) continue;
      final level = int.tryParse(match[1]!);
      if (level == null) continue;
      final id = match[2];
      final tag = match[3]!.toUpperCase();
      final value = match[4];
      while (stack.isNotEmpty && stack.last.level >= level) {
        stack.removeLast();
      }
      final node = GedcomNode(level: level, id: id, tag: tag, value: value);

      if (tag == 'CONT' || tag == 'CONC') {
        if (stack.isNotEmpty) {
          final parent = stack.last;
          if (tag == 'CONT') {
            parent.value = '${parent.value ?? ''}\n${value ?? ''}';
          } else {
            parent.value = '${parent.value ?? ''}${value ?? ''}';
          }
        }
        continue;
      }

      if (level == 0) {
        rootNodes.add(node);
        stack.clear();
        stack.add(node);
      } else {
        while (stack.isNotEmpty && stack.last.level >= level) {
          stack.removeLast();
        }
        if (stack.isNotEmpty) {
          stack.last.children.add(node);
        }
        stack.add(node);
      }
    }

    return rootNodes;
  }
}
