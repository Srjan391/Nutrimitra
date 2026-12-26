import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../models/diary.dart';
import '../providers/providers.dart';
import '../widgets/common.dart';

class WeightScreen extends ConsumerWidget {
  const WeightScreen({super.key});

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final controller = TextEditingController();
    final kg = await showDialog<double>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Log weight'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(suffixText: 'kg'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, double.tryParse(controller.text.replaceAll(',', '.'))),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (kg == null) return;
    if (kg <= 25 || kg >= 300) {
      if (context.mounted) showError(context, 'Enter a weight between 25 and 300 kg');
      return;
    }
    try {
      await ref.read(apiProvider).addWeight(kg);
      ref.invalidate(weightsProvider);
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('Weight')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _add(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('Log weight'),
      ),
      body: ref.watch(weightsProvider).when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => ErrorRetry(error: e, onRetry: () => ref.invalidate(weightsProvider)),
            data: (w) => w.entries.isEmpty
                ? const Center(child: Text('No weights yet. Log one to start your trend.'))
                : _WeightBody(history: w),
          ),
    );
  }
}

class _WeightBody extends StatelessWidget {
  const _WeightBody({required this.history});

  final WeightHistory history;

  @override
  Widget build(BuildContext context) {
    final entries = history.entries;
    final change = history.change4WeeksKg;
    final scheme = Theme.of(context).colorScheme;
    final first = entries.first.loggedAt;
    double x(DateTime t) => t.difference(first).inHours / 24;

    return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 96), children: [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${entries.last.weightKg} kg', style: Theme.of(context).textTheme.headlineMedium),
            Text(change == null
                ? 'Log again later to see your change'
                : '${change > 0 ? '+' : ''}${change.toStringAsFixed(1)} kg over the last 4 weeks'),
          ]),
        ),
      ),
      const SizedBox(height: 16),
      if (entries.length >= 2)
        SizedBox(
          height: 220,
          child: LineChart(LineChartData(
            gridData: const FlGridData(drawVerticalLine: false),
            borderData: FlBorderData(show: false),
            titlesData: FlTitlesData(
              topTitles: const AxisTitles(),
              rightTitles: const AxisTitles(),
              leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 40)),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 28,
                  interval: (x(entries.last.loggedAt) / 4).clamp(1, double.infinity),
                  getTitlesWidget: (value, meta) => SideTitleWidget(
                    meta: meta,
                    child: Text(DateFormat.MMMd().format(first.add(Duration(hours: (value * 24).round()))),
                        style: const TextStyle(fontSize: 11)),
                  ),
                ),
              ),
            ),
            lineBarsData: [
              LineChartBarData(
                spots: [for (final e in entries) FlSpot(x(e.loggedAt), e.weightKg)],
                color: scheme.primary,
                barWidth: 3,
                dotData: const FlDotData(show: true),
              ),
            ],
          )),
        ),
      const SizedBox(height: 16),
      for (final e in entries.reversed)
        ListTile(
          dense: true,
          title: Text('${e.weightKg} kg'),
          trailing: Text(DateFormat.yMMMd().add_jm().format(e.loggedAt)),
        ),
    ]);
  }
}
