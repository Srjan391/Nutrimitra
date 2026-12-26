import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../models/food.dart';
import '../providers/providers.dart';
import '../widgets/common.dart';
import 'portion_screen.dart';

/// Search dishes and products by name, or re-add a recent food with one tap.
/// Pops with the Food that was logged, or null.
class SearchFoodScreen extends ConsumerStatefulWidget {
  const SearchFoodScreen({super.key, required this.date, required this.mealType, this.predictionId, this.reason});

  final DateTime date;
  final String mealType;

  /// Set when the user arrived here from a dish photo, so the log keeps the link to that photo.
  final int? predictionId;

  /// Optional note shown at the top, e.g. why the photo didn't give guesses.
  final String? reason;

  @override
  ConsumerState<SearchFoodScreen> createState() => _SearchFoodScreenState();
}

class _SearchFoodScreenState extends ConsumerState<SearchFoodScreen> {
  final _query = TextEditingController();
  Timer? _debounce;
  Future<List<Food>>? _results;

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      setState(() => _results = text.trim().isEmpty ? null : ref.read(apiProvider).search(text.trim()));
    });
  }

  Future<void> _choose(Food food) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => PortionScreen(
          food: food,
          date: widget.date,
          mealType: widget.mealType,
          entryMethod: 'search',
          predictionId: widget.predictionId,
        ),
      ),
    );
    if (saved == true && mounted) Navigator.pop(context, food);
  }

  Future<void> _quickAdd(Food food) async {
    try {
      await ref.read(apiProvider).addLog(
            date: widget.date,
            mealType: widget.mealType,
            entryMethod: 'search',
            food: food,
            grams: food.servingG,
            predictionId: widget.predictionId,
          );
      if (mounted) Navigator.pop(context, food);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _query,
          autofocus: true,
          onChanged: _onChanged,
          decoration: const InputDecoration(hintText: 'Search dishes and products', border: InputBorder.none),
        ),
      ),
      body: Column(children: [
        if (widget.reason != null)
          MaterialBanner(content: Text(widget.reason!), actions: const [SizedBox.shrink()]),
        Expanded(child: _results == null ? _recent() : _searchResults()),
      ]),
    );
  }

  Widget _recent() {
    return ref.watch(recentFoodsProvider).when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ErrorRetry(error: e, onRetry: () => ref.invalidate(recentFoodsProvider)),
          data: (foods) => foods.isEmpty
              ? const Center(child: Text('Type to search, e.g. "momo" or "दाल"'))
              : ListView(children: [
                  const ListTile(title: Text('Recent and frequent')),
                  for (final f in foods)
                    ListTile(
                      title: Text(f.name),
                      subtitle: Text('${gramsText(f.servingG)} · ${kcalText(f.forGrams(f.servingG).kcal)}'),
                      onTap: () => _choose(f),
                      trailing: IconButton(
                        tooltip: 'Add ${gramsText(f.servingG)} again',
                        icon: const Icon(Icons.add_circle),
                        onPressed: () => _quickAdd(f),
                      ),
                    ),
                ]),
        );
  }

  Widget _searchResults() {
    return FutureBuilder<List<Food>>(
      future: _results,
      builder: (context, snap) {
        if (snap.hasError) return ErrorRetry(error: snap.error!, onRetry: () => _onChanged(_query.text));
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final foods = snap.data!;
        if (foods.isEmpty) return const Center(child: Text('Nothing found. Try another spelling.'));
        return ListView.builder(
          itemCount: foods.length,
          itemBuilder: (_, i) {
            final f = foods[i];
            return ListTile(
              leading: Icon(f.isDish ? Icons.rice_bowl : Icons.inventory_2),
              title: Text(f.name),
              subtitle: Text([if (f.subtitle.isNotEmpty) f.subtitle, '${f.kcal100g.round()} kcal / 100 g'].join(' · ')),
              onTap: () => _choose(f),
            );
          },
        );
      },
    );
  }
}
