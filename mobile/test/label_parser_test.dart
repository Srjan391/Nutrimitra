import 'package:flutter_test/flutter_test.dart';
import 'package:nutrimitra/services/label_parser.dart';

void main() {
  test('reads a simple English label', () {
    final r = parseLabelText('''
Nutrition Information
Per 100g
Energy 2092 kJ / 500 kcal
Protein 6.5 g
Carbohydrate 60 g
of which sugars 4 g
Total Fat 26 g
Saturated Fat 12 g
Sodium 450 mg''');
    expect(r.values, {'kcal_100g': 500, 'protein_100g': 6.5, 'carb_100g': 60, 'fat_100g': 26});
    expect(r.uncertain, isEmpty);
  });

  test('converts kJ when there is no kcal value', () {
    final r = parseLabelText('Energy 1046 kJ\nProtein 5g\nCarbohydrate 40g\nFat 3g');
    expect(r.values['kcal_100g'], 250.0);
  });

  test('reads a Nepali label with Devanagari digits', () {
    final r = parseLabelText('ऊर्जा ४०० kcal\nप्रोटिन १०.५ g\nकार्बोहाइड्रेट ७० g\nचिल्लो ९ g');
    expect(r.values, {'kcal_100g': 400, 'protein_100g': 10.5, 'carb_100g': 70, 'fat_100g': 9});
  });

  test('joins table cells that OCR returns as separate lines on the same row', () {
    const h = 20.0;
    final lines = [
      const OcrLine('Protein', left: 10, top: 100, right: 80, bottom: 100 + h),
      const OcrLine('Fat', left: 10, top: 130, right: 50, bottom: 130 + h),
      const OcrLine('8.2 g', left: 200, top: 102, right: 260, bottom: 102 + h),
      const OcrLine('3 g', left: 200, top: 131, right: 240, bottom: 131 + h),
      const OcrLine('Energy', left: 10, top: 70, right: 80, bottom: 70 + h),
      const OcrLine('120 kcal', left: 200, top: 69, right: 280, bottom: 69 + h),
      const OcrLine('Carbohydrate', left: 10, top: 160, right: 120, bottom: 160 + h),
      const OcrLine('20 g', left: 200, top: 161, right: 250, bottom: 161 + h),
    ];
    final r = parseLabel(lines);
    expect(r.values, {'kcal_100g': 120, 'protein_100g': 8.2, 'carb_100g': 20, 'fat_100g': 3});
  });

  test('flags missing values and OCR look-alike characters', () {
    final r = parseLabelText('Energy 350 kcal\nProtein 1O g\nFat 5 g');
    expect(r.values['protein_100g'], 10);
    expect(r.uncertain, containsAll(['protein_100g', 'carb_100g']));
    expect(r.values.containsKey('carb_100g'), isFalse);
  });

  test('flags energy that does not match the macros, and a bare number without a unit', () {
    final mismatch = parseLabelText('Energy 900 kcal\nProtein 5 g\nCarbohydrate 10 g\nFat 2 g');
    expect(mismatch.uncertain, contains('kcal_100g'));

    final noUnit = parseLabelText('Energy 160\nProtein 5 g\nCarbohydrate 30 g\nFat 2 g');
    expect(noUnit.values['kcal_100g'], 160);
    expect(noUnit.uncertain, contains('kcal_100g'));
  });
}
