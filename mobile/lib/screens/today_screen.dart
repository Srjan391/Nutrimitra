import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../models/diary.dart';
import '../providers/providers.dart';
import '../widgets/common.dart';
import 'add_food_sheet.dart';

class TodayScreen extends StatelessWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final today = dateOnly(DateTime.now());
    return Scaffold(
      appBar: AppBar(title: const Text('Today')),
      body: DayView(date: today),
      floatingActionButton: Consumer(
        builder: (context, ref, _) => FloatingActionButton.extended(
          onPressed: () => showAddFoodSheet(context, ref, date: today, mealType: mealForNow()),
          icon: const Icon(Icons.add),
          label: const Text('Add food'),
        ),
      ),
    );
  }
}

/// A past day opened from History.
class DayScreen extends StatelessWidget {
  const DayScreen({super.key, required this.date});

  final DateTime date;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(DateFormat.yMMMEd().format(date))),
      body: DayView(date: date),
    );
  }
}

/// Calories and macros left against the goal, and the day's meals.
class DayView extends ConsumerWidget {
  const DayView({super.key, required this.date});

  final DateTime date;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref.watch(summaryProvider(date)).when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ErrorRetry(error: e, onRetry: () => ref.invalidate(summaryProvider(date))),
          data: (s) => RefreshIndicator(
            onRefresh: () => ref.refresh(summaryProvider(date).future),
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 96), children: [
              _SummaryCard(summary: s),
              for (final meal in s.meals) _MealCard(date: date, meal: meal),
            ]),
          ),
        );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.summary});

  final DaySummary summary;

  @override
  Widget build(BuildContext context) {
    final target = summary.target;
    if (target == null) {
      return const Card(child: Padding(padding: EdgeInsets.all(16), child: Text('No target set for this day.')));
    }
    final eaten = summary.eaten;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          CalorieRing(eaten: eaten.kcal, target: target.kcal),
          const SizedBox(height: 8),
          Text('${eaten.kcal.round()} of ${target.kcal} kcal eaten'),
          const SizedBox(height: 16),
          MacroBar(label: 'Protein', eaten: eaten.proteinG, target: target.proteinG, color: Colors.indigo),
          const SizedBox(height: 10),
          MacroBar(label: 'Carbohydrate', eaten: eaten.carbG, target: target.carbG, color: Colors.orange),
          const SizedBox(height: 10),
          MacroBar(label: 'Fat', eaten: eaten.fatG, target: target.fatG, color: Colors.pink),
        ]),
      ),
    );
  }
}

class _MealCard extends ConsumerWidget {
  const _MealCard({required this.date, required this.meal});

  final DateTime date;
  final Meal meal;

  Future<void> _delete(BuildContext context, WidgetRef ref, LogEntry entry) async {
    try {
      await ref.read(apiProvider).deleteLog(entry.id);
      refreshDiary(ref);
    } catch (e) {
      if (context.mounted) showError(context, e);
      refreshDiary(ref);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void add() => showAddFoodSheet(context, ref, date: date, mealType: meal.mealType);
    return Card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ListTile(
          title: Text(mealLabel(meal.mealType), style: Theme.of(context).textTheme.titleMedium),
          subtitle: meal.entries.isEmpty ? null : Text(kcalText(meal.totals.kcal)),
          trailing: IconButton(tooltip: 'Add to ${mealLabel(meal.mealType)}', icon: const Icon(Icons.add_circle_outline), onPressed: add),
        ),
        if (meal.entries.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(onPressed: add, icon: const Icon(Icons.add), label: const Text('Not logged yet — add food')),
            ),
          ),
        for (final e in meal.entries)
          Dismissible(
            key: ValueKey(e.id),
            direction: DismissDirection.endToStart,
            background: Container(
              color: Theme.of(context).colorScheme.errorContainer,
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.only(right: 16),
              child: const Icon(Icons.delete),
            ),
            onDismissed: (_) => _delete(context, ref, e),
            child: ListTile(
              dense: true,
              title: Text(e.foodName),
              subtitle: Text(gramsText(e.grams)),
              trailing: Text(kcalText(e.nutrition.kcal)),
            ),
          ),
      ]),
    );
  }
}
