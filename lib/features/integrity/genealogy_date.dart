/// A date interval, not a claim that a year-only date happened on January 1.
class GenealogyDate {
  const GenealogyDate({this.date, this.qualifier, this.earliest, this.latest});
  final DateTime? date;
  final String? qualifier;
  final DateTime? earliest;
  final DateTime? latest;

  static GenealogyDate parse(String? input) {
    if (input == null || input.trim().isEmpty) return const GenealogyDate();
    final raw = input.trim().toUpperCase().replaceAll(RegExp(r'\s+'), ' ');
    final range = RegExp(r'^BET (.+) AND (.+)$').firstMatch(raw);
    if (range != null) {
      final start = parse(range[1]);
      final end = parse(range[2]);
      if (start.earliest != null &&
          end.latest != null &&
          !start.earliest!.isAfter(end.latest!)) {
        return GenealogyDate(
          date: start.date,
          qualifier: raw,
          earliest: start.earliest,
          latest: end.latest,
        );
      }
      return GenealogyDate(qualifier: raw);
    }
    final match = RegExp(
      r'^(?:(ABT|EST|CAL|BEF|AFT) )?(?:(\d{1,2}) )?(?:(JAN|FEB|MAR|APR|MAY|JUN|JUL|AUG|SEP|OCT|NOV|DEC) )?(\d{3,4})$',
    ).firstMatch(raw);
    if (match == null) return GenealogyDate(qualifier: raw);
    const months = [
      'JAN',
      'FEB',
      'MAR',
      'APR',
      'MAY',
      'JUN',
      'JUL',
      'AUG',
      'SEP',
      'OCT',
      'NOV',
      'DEC',
    ];
    final year = int.parse(match[4]!);
    final month = match[3] == null ? 1 : months.indexOf(match[3]!) + 1;
    final day = int.tryParse(match[2] ?? '') ?? 1;
    if (year < 1 || (match[2] != null && match[3] == null)) {
      return GenealogyDate(qualifier: raw);
    }
    final date = DateTime.utc(year, month, day);
    if (date.year != year || date.month != month || date.day != day) {
      return GenealogyDate(qualifier: raw);
    }
    final end = match[2] != null
        ? date
        : match[3] != null
        ? DateTime.utc(year, month + 1, 0)
        : DateTime.utc(year, 12, 31);
    final q = match[1];
    // Preserve raw precision even without a qualifier; schema 15 has no precision column.
    return switch (q) {
      'BEF' => GenealogyDate(
        date: date,
        qualifier: raw,
        latest: date.subtract(const Duration(days: 1)),
      ),
      'AFT' => GenealogyDate(
        date: date,
        qualifier: raw,
        earliest: end.add(const Duration(days: 1)),
      ),
      'ABT' || 'EST' || 'CAL' => GenealogyDate(
        date: date,
        qualifier: raw,
        earliest: DateTime.utc(year - 2, month, day),
        latest: DateTime.utc(end.year + 2, end.month, end.day),
      ),
      _ => GenealogyDate(
        date: date,
        qualifier: raw,
        earliest: date,
        latest: end,
      ),
    };
  }

  static GenealogyDate fromFields(DateTime? date, String? qualifier) {
    if (qualifier != null && qualifier.trim().isNotEmpty) {
      final q = qualifier.trim();
      if (RegExp(r'\d').hasMatch(q) || date == null) return parse(q);
      return parse('$q ${_text(date)}');
    }
    return date == null ? const GenealogyDate() : parse(_text(date));
  }

  static String _text(DateTime date) =>
      '${date.day} ${const ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'][date.month - 1]} ${date.year}';
}
