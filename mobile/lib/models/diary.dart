import 'food.dart';

const mealTypes = ['breakfast', 'lunch', 'dinner', 'snack'];

String mealLabel(String meal) => switch (meal) {
      'breakfast' => 'Breakfast',
      'lunch' => 'Lunch',
      'dinner' => 'Dinner',
      _ => 'Snacks',
    };

/// The meal a new entry most likely belongs to, from the time of day.
String mealForNow([DateTime? now]) {
  final hour = (now ?? DateTime.now()).hour;
  if (hour < 11) return 'breakfast';
  if (hour < 16) return 'lunch';
  if (hour < 22) return 'dinner';
  return 'snack';
}

String isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

class Target {
  const Target({required this.kcal, required this.proteinG, required this.carbG, required this.fatG});

  final int kcal;
  final int proteinG;
  final int carbG;
  final int fatG;

  factory Target.fromJson(Map<String, dynamic> j) => Target(
        kcal: j['kcal'] as int,
        proteinG: j['protein_g'] as int,
        carbG: j['carb_g'] as int,
        fatG: j['fat_g'] as int,
      );
}

class LogEntry {
  const LogEntry({
    required this.id,
    required this.foodName,
    required this.mealType,
    required this.grams,
    required this.nutrition,
  });

  final int id;
  final String foodName;
  final String mealType;
  final double grams;
  final Nutrition nutrition;

  factory LogEntry.fromJson(Map<String, dynamic> j) => LogEntry(
        id: j['id'] as int,
        foodName: j['food_name'] as String,
        mealType: j['meal_type'] as String,
        grams: (j['grams'] as num).toDouble(),
        nutrition: Nutrition.fromJson(j),
      );
}

class Meal {
  const Meal({required this.mealType, required this.totals, required this.entries});

  final String mealType;
  final Nutrition totals;
  final List<LogEntry> entries;

  factory Meal.fromJson(Map<String, dynamic> j) => Meal(
        mealType: j['meal_type'] as String,
        totals: Nutrition.fromJson(j['totals'] as Map<String, dynamic>),
        entries: [for (final e in j['entries'] as List) LogEntry.fromJson(e as Map<String, dynamic>)],
      );
}

class DaySummary {
  const DaySummary({required this.date, required this.target, required this.eaten, required this.kcalLeft, required this.meals});

  final DateTime date;
  final Target? target;
  final Nutrition eaten;
  final double? kcalLeft;
  final List<Meal> meals;

  factory DaySummary.fromJson(Map<String, dynamic> j) => DaySummary(
        date: DateTime.parse(j['date'] as String),
        target: j['target'] == null ? null : Target.fromJson(j['target'] as Map<String, dynamic>),
        eaten: Nutrition.fromJson(j['eaten'] as Map<String, dynamic>),
        kcalLeft: (j['kcal_left'] as num?)?.toDouble(),
        meals: [for (final m in j['meals'] as List) Meal.fromJson(m as Map<String, dynamic>)],
      );
}

class HistoryDay {
  const HistoryDay({required this.date, required this.kcal, required this.targetKcal, required this.rollingAvgKcal});

  final DateTime date;
  final double kcal;
  final int? targetKcal;
  final double rollingAvgKcal;

  factory HistoryDay.fromJson(Map<String, dynamic> j) => HistoryDay(
        date: DateTime.parse(j['date'] as String),
        kcal: (j['kcal'] as num).toDouble(),
        targetKcal: j['target_kcal'] as int?,
        rollingAvgKcal: (j['rolling_avg_kcal'] as num).toDouble(),
      );
}

class History {
  const History({required this.days, required this.averageKcal});

  final List<HistoryDay> days;
  final double averageKcal;

  factory History.fromJson(Map<String, dynamic> j) => History(
        days: [for (final d in j['days'] as List) HistoryDay.fromJson(d as Map<String, dynamic>)],
        averageKcal: (j['average_kcal'] as num).toDouble(),
      );
}

class WeightEntry {
  const WeightEntry({required this.weightKg, required this.loggedAt});

  final double weightKg;
  final DateTime loggedAt;

  factory WeightEntry.fromJson(Map<String, dynamic> j) => WeightEntry(
        weightKg: (j['weight_kg'] as num).toDouble(),
        loggedAt: DateTime.parse(j['logged_at'] as String).toLocal(),
      );
}

class WeightHistory {
  const WeightHistory({required this.entries, required this.change4WeeksKg});

  final List<WeightEntry> entries;
  final double? change4WeeksKg;

  factory WeightHistory.fromJson(Map<String, dynamic> j) => WeightHistory(
        entries: [for (final e in j['entries'] as List) WeightEntry.fromJson(e as Map<String, dynamic>)],
        change4WeeksKg: (j['change_4_weeks_kg'] as num?)?.toDouble(),
      );
}
