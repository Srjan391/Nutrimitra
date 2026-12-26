import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../models/diary.dart';
import '../providers/providers.dart';
import '../widgets/common.dart';
import 'today_screen.dart';

/// Calories per day for the last week or month against the goal, with a 7-day rolling average.
class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  int _days = 7;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('History')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        SegmentedButton<int>(
          segments: const [ButtonSegment(value: 7, label: Text('7 days')), ButtonSegment(value: 30, label: Text('30 days'))],
          selected: {_days},
          onSelectionChanged: (s) => setState(() => _days = s.first),
        ),
        const SizedBox(height: 16),
        ref.watch(historyProvider(_days)).when(
              loading: () => const Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator())),
              error: (e, _) => ErrorRetry(error: e, onRetry: () => ref.invalidate(historyProvider(_days))),
              data: (h) => _HistoryBody(history: h),
            ),
      ]),
    );
  }
}

class _HistoryBody extends StatelessWidget {
  const _HistoryBody({required this.history});

  final History history;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final goal = history.days.last.targetKcal;
    final diff = goal == null ? null : history.averageKcal - goal;

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Average ${kcalText(history.averageKcal)} a day', style: Theme.of(context).textTheme.titleMedium),
            if (diff != null)
              Text(diff.abs() < 50
                  ? 'Right on your goal of $goal kcal'
                  : '${diff.abs().round()} kcal ${diff > 0 ? 'over' : 'under'} your goal of $goal kcal'),
          ]),
        ),
      ),
      const SizedBox(height: 16),
      SizedBox(height: 240, child: _CalorieChart(history: history)),
      const SizedBox(height: 8),
      Wrap(spacing: 16, alignment: WrapAlignment.center, children: [
        _Legend(color: scheme.primary, label: 'Calories eaten'),
        _Legend(color: scheme.tertiary.withValues(alpha: 0.5), label: '7-day average'),
        _Legend(color: scheme.error, label: 'Goal', line: true),
      ]),
      const SizedBox(height: 24),
      Text('Diary', style: Theme.of(context).textTheme.titleMedium),
      for (final d in history.days.reversed)
        ListTile(
          title: Text(DateFormat.MMMEd().format(d.date)),
          subtitle: Text('7-day average ${kcalText(d.rollingAvgKcal)}'),
          trailing: Text(d.kcal == 0 ? 'Nothing logged' : kcalText(d.kcal)),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => DayScreen(date: d.date))),
        ),
    ]);
  }
}

class _CalorieChart extends StatelessWidget {
  const _CalorieChart({required this.history});

  final History history;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final days = history.days;
    final goal = days.last.targetKcal;
    final maxValue = [for (final d in days) math.max(d.kcal, d.rollingAvgKcal), (goal ?? 0).toDouble()].reduce(math.max);
    final maxY = (maxValue * 1.15 / 500).ceil() * 500.0;
    final narrow = days.length > 7;

    return BarChart(BarChartData(
      maxY: maxY == 0 ? 2500 : maxY,
      barTouchData: BarTouchData(enabled: false),
      gridData: const FlGridData(drawVerticalLine: false),
      borderData: FlBorderData(show: false),
      extraLinesData: ExtraLinesData(horizontalLines: [
        if (goal != null) HorizontalLine(y: goal.toDouble(), color: scheme.error, strokeWidth: 2, dashArray: [6, 4]),
      ]),
      titlesData: FlTitlesData(
        topTitles: const AxisTitles(),
        rightTitles: const AxisTitles(),
        leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 44)),
        bottomTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            getTitlesWidget: (value, meta) {
              final i = value.toInt();
              // For 30 days only label every 5th bar so the dates fit.
              if (narrow && i % 5 != days.length % 5) return const SizedBox.shrink();
              return SideTitleWidget(
                meta: meta,
                child: Text(narrow ? DateFormat.d().format(days[i].date) : DateFormat.E().format(days[i].date),
                    style: const TextStyle(fontSize: 11)),
              );
            },
          ),
        ),
      ),
      barGroups: [
        for (var i = 0; i < days.length; i++)
          BarChartGroupData(x: i, barsSpace: 1, barRods: [
            BarChartRodData(toY: days[i].kcal, color: scheme.primary, width: narrow ? 4 : 12),
            BarChartRodData(toY: days[i].rollingAvgKcal, color: scheme.tertiary.withValues(alpha: 0.5), width: narrow ? 3 : 8),
          ]),
      ],
    ));
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label, this.line = false});

  final Color color;
  final String label;
  final bool line;

  @override
  Widget build(BuildContext context) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(width: 14, height: line ? 3 : 14, color: color),
      const SizedBox(width: 6),
      Text(label, style: Theme.of(context).textTheme.bodySmall),
    ]);
  }
}
