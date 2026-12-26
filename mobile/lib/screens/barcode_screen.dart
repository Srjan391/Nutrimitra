import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../providers/providers.dart';
import '../services/scanners.dart';
import 'label_scan_screen.dart';
import 'portion_screen.dart';
import 'search_food_screen.dart';

/// Photograph a barcode. Known products go to the portion screen; unknown ones get the label-scan option.
class BarcodeScreen extends ConsumerStatefulWidget {
  const BarcodeScreen({super.key, required this.date, required this.mealType});

  final DateTime date;
  final String mealType;

  @override
  ConsumerState<BarcodeScreen> createState() => _BarcodeScreenState();
}

class _BarcodeScreenState extends ConsumerState<BarcodeScreen> {
  bool _busy = false;
  String? _barcode;
  String? _problem;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scan());
  }

  Future<void> _scan() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.camera, maxWidth: 1600);
    if (!mounted) return;
    if (picked == null) {
      if (_barcode == null && _problem == null) Navigator.pop(context);
      return;
    }
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      final code = await readBarcode(File(picked.path));
      if (code == null) {
        setState(() => _problem = "Couldn't find a barcode in the photo. Hold the phone closer and keep it steady.");
        return;
      }
      _barcode = code;
      final product = await ref.read(apiProvider).productByBarcode(code);
      if (!mounted) return;
      if (product == null) {
        setState(() => _problem = "We couldn't find this product ($code) anywhere.");
        return;
      }
      await _open(PortionScreen(
        food: product,
        date: widget.date,
        mealType: widget.mealType,
        entryMethod: 'barcode',
      ));
    } catch (e) {
      if (mounted) setState(() => _problem = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Open the next step; if it logged something, close this screen with that result.
  Future<void> _open(Widget screen) async {
    final result = await Navigator.push<Object?>(context, MaterialPageRoute(builder: (_) => screen));
    if (result != null && result != false && mounted) Navigator.pop(context, result);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Scan barcode')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Icon(Icons.qr_code_scanner, size: 72),
          const SizedBox(height: 16),
          if (_busy) ...[
            const LinearProgressIndicator(),
            const SizedBox(height: 8),
            const Text('Looking up the product…', textAlign: TextAlign.center),
          ],
          if (_problem != null) ...[
            Text(_problem!, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 24),
            if (_barcode != null)
              FilledButton.icon(
                onPressed: () => _open(LabelScanScreen(date: widget.date, mealType: widget.mealType, barcode: _barcode)),
                icon: const Icon(Icons.document_scanner),
                label: const Text('Scan the nutrition label'),
              ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => _open(SearchFoodScreen(date: widget.date, mealType: widget.mealType)),
              icon: const Icon(Icons.search),
              label: const Text('Search manually'),
            ),
          ],
          const Spacer(),
          TextButton.icon(
            onPressed: _busy ? null : _scan,
            icon: const Icon(Icons.camera_alt),
            label: const Text('Scan again'),
          ),
        ]),
      ),
    );
  }
}
