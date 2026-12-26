import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/food.dart';

String kcalText(double kcal) => '${kcal.round()} kcal';
String gramsText(double g) => g >= 10 ? '${g.round()} g' : '${g.toStringAsFixed(1)} g';

void showError(BuildContext context, Object error) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text('$error')));
}

/// Shown when a request fails, with a retry button.
class ErrorRetry extends StatelessWidget {
  const ErrorRetry({super.key, required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.cloud_off, size: 48),
          const SizedBox(height: 12),
          Text('$error', textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton(onPressed: onRetry, child: const Text('Try again')),
        ]),
      ),
    );
  }
}

/// Ring showing calories eaten against the daily goal, with kcal left in the middle.
class CalorieRing extends StatelessWidget {
  const CalorieRing({super.key, required this.eaten, required this.target});

  final double eaten;
  final int target;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final over = eaten > target;
    final left = (target - eaten).round();
    return SizedBox(
      width: 150,
      height: 150,
      child: Stack(alignment: Alignment.center, children: [
        SizedBox.expand(
          child: CircularProgressIndicator(
            value: target == 0 ? 0 : math.min(eaten / target, 1),
            strokeWidth: 12,
            backgroundColor: scheme.surfaceContainerHighest,
            color: over ? scheme.error : scheme.primary,
          ),
        ),
        Column(mainAxisSize: MainAxisSize.min, children: [
          Text('${left.abs()}', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold)),
          Text(over ? 'kcal over' : 'kcal left'),
        ]),
      ]),
    );
  }
}

class MacroBar extends StatelessWidget {
  const MacroBar({super.key, required this.label, required this.eaten, required this.target, required this.color});

  final String label;
  final double eaten;
  final int target;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text(label)),
        Text('${eaten.round()} / $target g', style: Theme.of(context).textTheme.bodySmall),
      ]),
      const SizedBox(height: 4),
      LinearProgressIndicator(
        value: target == 0 ? 0 : math.min(eaten / target, 1),
        minHeight: 8,
        borderRadius: BorderRadius.circular(4),
        color: color,
      ),
    ]);
  }
}

/// One line of kcal / protein / carb / fat.
class NutritionRow extends StatelessWidget {
  const NutritionRow(this.n, {super.key});

  final Nutrition n;

  @override
  Widget build(BuildContext context) {
    Widget cell(String value, String name) => Expanded(
          child: Column(children: [
            Text(value, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
            Text(name, style: Theme.of(context).textTheme.bodySmall),
          ]),
        );
    return Row(children: [
      cell('${n.kcal.round()}', 'kcal'),
      cell(gramsText(n.proteinG), 'protein'),
      cell(gramsText(n.carbG), 'carbs'),
      cell(gramsText(n.fatG), 'fat'),
    ]);
  }
}
