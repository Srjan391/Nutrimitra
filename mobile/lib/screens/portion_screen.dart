import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../models/diary.dart';
import '../models/food.dart';
import '../providers/providers.dart';
import '../widgets/common.dart';

/// Choose how much was eaten, see the nutrition for that amount, and save it to the diary.
/// Pops with true when saved.
class PortionScreen extends ConsumerStatefulWidget {
  const PortionScreen({
    super.key,
    required this.food,
    required this.date,
    required this.mealType,
    required this.entryMethod,
    this.predictionId,
  });

  final Food food;
  final DateTime date;
  final String mealType;
  final String entryMethod; // photo | barcode | label | search
  final int? predictionId;

  @override
  ConsumerState<PortionScreen> createState() => _PortionScreenState();
}

enum _Size { small, regular, large, grams }

class _PortionScreenState extends ConsumerState<PortionScreen> {
  _Size _size = _Size.regular;
  late final _grams = TextEditingController(text: widget.food.servingG.round().toString());
  late String _meal = widget.mealType;
  bool _busy = false;

  @override
  void dispose() {
    _grams.dispose();
    super.dispose();
  }

  double? get _amount => switch (_size) {
        _Size.small => widget.food.servingG * 0.5,
        _Size.regular => widget.food.servingG,
        _Size.large => widget.food.servingG * 1.5,
        _Size.grams => double.tryParse(_grams.text),
      };

  Future<void> _save() async {
    final grams = _amount;
    if (grams == null || grams <= 0 || grams > 5000) {
      showError(context, 'Enter an amount between 1 and 5000 g');
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(apiProvider).addLog(
            date: widget.date,
            mealType: _meal,
            entryMethod: widget.entryMethod,
            food: widget.food,
            grams: grams,
            predictionId: widget.predictionId,
          );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final food = widget.food;
    final grams = _amount;
    final serving = food.servingG.round();
    return Scaffold(
      appBar: AppBar(title: const Text('How much?')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(food.name, style: Theme.of(context).textTheme.headlineSmall),
        if (food.subtitle.isNotEmpty) Text(food.subtitle),
        if (food.isPending)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Chip(avatar: Icon(Icons.hourglass_top, size: 18), label: Text('Waiting for admin review')),
          ),
        const SizedBox(height: 16),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (size, label) in [
            (_Size.small, 'Small (${(serving * 0.5).round()} g)'),
            (_Size.regular, 'Regular ($serving g)'),
            (_Size.large, 'Large (${(serving * 1.5).round()} g)'),
            (_Size.grams, 'Grams'),
          ])
            ChoiceChip(label: Text(label), selected: _size == size, onSelected: (_) => setState(() => _size = size)),
        ]),
        if (_size == _Size.grams) ...[
          const SizedBox(height: 12),
          TextField(
            controller: _grams,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Amount', suffixText: 'g'),
            onChanged: (_) => setState(() {}),
          ),
        ],
        const SizedBox(height: 24),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: grams == null || grams <= 0
                ? const Text('Enter an amount')
                : Column(children: [
                    Text('For ${gramsText(grams)}'),
                    const SizedBox(height: 12),
                    NutritionRow(food.forGrams(grams)),
                  ]),
          ),
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(
          initialValue: _meal,
          decoration: const InputDecoration(labelText: 'Meal'),
          items: [for (final m in mealTypes) DropdownMenuItem(value: m, child: Text(mealLabel(m)))],
          onChanged: (v) => setState(() => _meal = v!),
        ),
        const SizedBox(height: 24),
        FilledButton(onPressed: _busy ? null : _save, child: const Text('Add to diary')),
      ]),
    );
  }
}
