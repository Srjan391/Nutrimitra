import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../models/food.dart';
import '../providers/providers.dart';
import '../services/dish_classifier.dart';
import '../services/nutrimitra_api.dart';
import 'portion_screen.dart';
import 'search_food_screen.dart';

/// Photograph a plate, see the top 3 guesses, confirm one or search instead.
/// Below 60% confidence the guesses are skipped and the user goes straight to search.
class DishPhotoScreen extends ConsumerStatefulWidget {
  const DishPhotoScreen({super.key, required this.date, required this.mealType});

  final DateTime date;
  final String mealType;

  @override
  ConsumerState<DishPhotoScreen> createState() => _DishPhotoScreenState();
}

class _DishPhotoScreenState extends ConsumerState<DishPhotoScreen> {
  File? _photo;
  PredictionResult? _prediction;
  String? _status;
  bool _resolved = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _takePhoto());
  }

  Future<void> _takePhoto() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.camera, maxWidth: 1024, imageQuality: 85);
    if (!mounted) return;
    if (picked == null) {
      if (_photo == null) Navigator.pop(context);
      return;
    }
    setState(() {
      _photo = File(picked.path);
      _prediction = null;
      _status = 'Recognising the dish…';
    });

    try {
      final guesses = await ref.read(dishClassifierProvider).classify(_photo!);
      final prediction = await ref.read(apiProvider).recordPrediction(guesses);
      if (!mounted) return;
      setState(() {
        _prediction = prediction;
        _resolved = false;
        _status = null;
      });
      if (prediction.goToSearch) {
        await _search("We're not sure what this dish is, so please search for it.");
      }
    } on ClassifierUnavailable catch (e) {
      if (mounted) await _search('$e Search for the dish instead.', recordPhoto: false);
    } catch (e) {
      if (mounted) setState(() => _status = '$e');
    }
  }

  Future<void> _resolve(int? dishId) async {
    final prediction = _prediction;
    if (prediction == null || _resolved) return;
    _resolved = true;
    try {
      await ref.read(apiProvider).resolvePrediction(prediction.id, dishId);
    } catch (_) {
      // Only affects the admin accuracy report; never block the user over it.
    }
  }

  Future<void> _confirm(Food dish) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => PortionScreen(
          food: dish,
          date: widget.date,
          mealType: widget.mealType,
          entryMethod: 'photo',
          predictionId: _prediction!.id,
        ),
      ),
    );
    if (saved == true) {
      await _resolve(dish.id);
      if (mounted) Navigator.pop(context, true);
    }
  }

  /// Manual search. The photo is discarded; if the user picks a dish, it is recorded as the correct answer.
  /// [closeOnCancel]: leave the photo screen too if the user backs out of search without adding anything.
  Future<void> _search(String reason, {bool recordPhoto = true, bool closeOnCancel = true}) async {
    final food = await Navigator.push<Food>(
      context,
      MaterialPageRoute(
        builder: (_) => SearchFoodScreen(
          date: widget.date,
          mealType: widget.mealType,
          predictionId: recordPhoto ? _prediction?.id : null,
          reason: reason,
        ),
      ),
    );
    if (!mounted || (food == null && !closeOnCancel)) return;
    if (recordPhoto) await _resolve(food != null && food.isDish ? food.id : null);
    if (mounted) Navigator.pop(context, food);
  }

  @override
  Widget build(BuildContext context) {
    final prediction = _prediction;
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _resolve(null);
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Photo of a dish')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          if (_photo != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.file(_photo!, height: 220, fit: BoxFit.cover),
            ),
          const SizedBox(height: 16),
          if (_status != null) ...[
            if (_status!.endsWith('…')) const LinearProgressIndicator(),
            const SizedBox(height: 8),
            Text(_status!, textAlign: TextAlign.center),
          ],
          if (prediction != null && !prediction.goToSearch) ...[
            Text('Is it one of these?', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            for (final g in prediction.guesses)
              Card(
                child: ListTile(
                  enabled: g.dish != null,
                  title: Text(g.dish?.name ?? g.label),
                  subtitle: Text(g.dish == null ? 'Not in the dish list yet' : g.dish!.nameNe),
                  trailing: Text('${(g.confidence * 100).round()}%'),
                  onTap: g.dish == null ? null : () => _confirm(g.dish!),
                ),
              ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => _search('Search for the dish in your photo.', closeOnCancel: false),
              icon: const Icon(Icons.search),
              label: const Text('None of these? Search manually'),
            ),
          ],
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: () {
              _resolve(null);
              _takePhoto();
            },
            icon: const Icon(Icons.camera_alt),
            label: const Text('Take another photo'),
          ),
        ]),
      ),
    );
  }
}
