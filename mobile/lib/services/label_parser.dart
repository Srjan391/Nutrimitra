/// Reads energy, protein, carbohydrate and fat per 100 g out of OCR text from a nutrition label.
///
/// Works on text lines with their positions, because labels are tables: "Protein" and "5.2 g" are
/// often separate OCR lines on the same row. English and Nepali (Devanagari) labels are supported.
library;

class OcrLine {
  const OcrLine(this.text, {required this.left, required this.top, required this.right, required this.bottom});

  final String text;
  final double left;
  final double top;
  final double right;
  final double bottom;

  double get centerY => (top + bottom) / 2;
  double get height => bottom - top;
}

class LabelReading {
  const LabelReading({required this.values, required this.uncertain});

  /// Keys: kcal_100g, protein_100g, carb_100g, fat_100g. Missing if not found at all.
  final Map<String, double> values;

  /// Fields the user should check by hand: not found, read from a messy token, or implausible.
  final Set<String> uncertain;
}

const nutrientFields = ['kcal_100g', 'protein_100g', 'carb_100g', 'fat_100g'];

const _keywords = {
  'kcal_100g': ['energy', 'calorie', 'ऊर्जा', 'उर्जा', 'शक्ति', 'क्यालोरी'],
  'protein_100g': ['protein', 'प्रोटिन', 'प्रोटीन'],
  'carb_100g': ['carbohydrate', 'carbs', 'कार्बोहाइड्रेट', 'कार्बोहाइड्रेड', 'कार्बोहाईड्रेट'],
  'fat_100g': ['fat', 'चिल्लो', 'वसा'],
};

// Sub-rows that must not be mistaken for the main nutrient row.
const _excluded = ['saturated', 'trans', 'sugar', 'fibre', 'fiber', 'संतृप्त', 'चिनी'];

const _devanagariDigits = '०१२३४५६७८९';
const _kjPerKcal = 4.184;

final _number = RegExp(r'(\d+(?:[.,]\d+)?)\s*(kcal|kj|mg|g)?', caseSensitive: false);
// A token that is a number apart from OCR look-alikes: O/o for 0, l/I for 1, S for 5.
final _messyNumber = RegExp(r'(?<![A-Za-z])(?=[\dOoIlS.,]*\d)[\dOoIlS]+(?:[.,][\dOoIlS]+)?');

LabelReading parseLabel(List<OcrLine> lines) {
  final values = <String, double>{};
  final uncertain = <String>{};

  for (final field in nutrientFields) {
    final keywordLine = _findKeywordLine(lines, field);
    if (keywordLine == null) {
      uncertain.add(field);
      continue;
    }
    var row = _rowText(lines, keywordLine);
    final cleaned = _fixLookAlikes(row);
    if (cleaned != row) uncertain.add(field);
    row = cleaned;

    final value = field == 'kcal_100g' ? _energyKcal(row, uncertain) : _grams(row);
    if (value == null) {
      uncertain.add(field);
    } else {
      values[field] = value;
    }
  }

  _sanityCheck(values, uncertain);
  return LabelReading(values: values, uncertain: uncertain);
}

/// Convenience for plain text without positions (each line is its own row).
LabelReading parseLabelText(String text) {
  final rows = text.split('\n');
  return parseLabel([
    for (var i = 0; i < rows.length; i++) OcrLine(rows[i], left: 0, top: i * 10.0, right: 100, bottom: i * 10.0 + 8),
  ]);
}

String _normalise(String s) {
  final buffer = StringBuffer();
  for (final ch in s.runes.map(String.fromCharCode)) {
    final d = _devanagariDigits.indexOf(ch);
    buffer.write(d >= 0 ? '$d' : ch);
  }
  return buffer.toString().toLowerCase();
}

OcrLine? _findKeywordLine(List<OcrLine> lines, String field) {
  for (final line in lines) {
    final text = _normalise(line.text);
    if (_excluded.any(text.contains)) continue;
    if (_keywords[field]!.any(text.contains)) return line;
  }
  return null;
}

/// The keyword line plus everything to its right on the same row, left to right.
String _rowText(List<OcrLine> lines, OcrLine keyword) {
  final tolerance = keyword.height * 0.6;
  final row = lines
      .where((l) => l == keyword || ((l.centerY - keyword.centerY).abs() <= tolerance && l.left >= keyword.left))
      .toList()
    ..sort((a, b) => a.left.compareTo(b.left));
  // Strip "per 100 g" headings so their 100 isn't read as the value.
  final text = row.map((l) => _normalise(l.text)).join(' ');
  return text.replaceAll(RegExp(r'per\s*100\s*g|100\s*g\s*मा|प्रति\s*100\s*g?'), ' ');
}

String _fixLookAlikes(String row) => row.replaceAllMapped(_messyNumber, (m) {
      final token = m[0]!;
      if (RegExp(r'^[\d.,]+$').hasMatch(token)) return token;
      return token.replaceAll(RegExp('[Oo]'), '0').replaceAll(RegExp('[Il]'), '1').replaceAll('S', '5');
    });

double _parse(String s) => double.parse(s.replaceAll(',', '.'));

double? _energyKcal(String row, Set<String> uncertain) {
  final matches = _number.allMatches(row).toList();
  for (final m in matches) {
    if (m[2]?.toLowerCase() == 'kcal') return _parse(m[1]!);
  }
  for (final m in matches) {
    if (m[2]?.toLowerCase() == 'kj') return double.parse((_parse(m[1]!) / _kjPerKcal).toStringAsFixed(1));
  }
  // A bare number: probably kcal, but the unit is a guess.
  if (matches.isNotEmpty) {
    uncertain.add('kcal_100g');
    return _parse(matches.first[1]!);
  }
  return null;
}

double? _grams(String row) {
  for (final m in _number.allMatches(row)) {
    if (m[2]?.toLowerCase() == 'mg') continue;
    return _parse(m[1]!);
  }
  return null;
}

void _sanityCheck(Map<String, double> v, Set<String> uncertain) {
  for (final f in ['protein_100g', 'carb_100g', 'fat_100g']) {
    if ((v[f] ?? 0) > 100) uncertain.add(f);
  }
  if ((v['kcal_100g'] ?? 0) > 900) uncertain.add('kcal_100g');

  // Energy should roughly match 4/4/9 kcal per gram of protein/carb/fat.
  if (v.length == 4) {
    final fromMacros = 4 * v['protein_100g']! + 4 * v['carb_100g']! + 9 * v['fat_100g']!;
    final kcal = v['kcal_100g']!;
    if (fromMacros > 0 && (kcal - fromMacros).abs() / fromMacros > 0.25) uncertain.add('kcal_100g');
  }
}
