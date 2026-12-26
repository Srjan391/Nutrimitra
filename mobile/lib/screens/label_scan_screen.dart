import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../providers/providers.dart';
import '../services/label_parser.dart';
import '../services/scanners.dart';
import '../widgets/common.dart';
import 'portion_screen.dart';

const _fieldLabels = {
  'kcal_100g': ('Energy', 'kcal'),
  'protein_100g': ('Protein', 'g'),
  'carb_100g': ('Carbohydrate', 'g'),
  'fat_100g': ('Fat', 'g'),
};

/// Photograph a nutrition label, check what was read, and add the product.
/// The product is saved as "pending review" until an admin approves it.
class LabelScanScreen extends ConsumerStatefulWidget {
  const LabelScanScreen({super.key, required this.date, required this.mealType, this.barcode});

  final DateTime date;
  final String mealType;
  final String? barcode;

  @override
  ConsumerState<LabelScanScreen> createState() => _LabelScanScreenState();
}

class _LabelScanScreenState extends ConsumerState<LabelScanScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _brand = TextEditingController();
  final _values = {for (final f in nutrientFields) f: TextEditingController()};
  File? _photo;
  Set<String> _uncertain = {};
  bool _reading = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _takePhoto());
  }

  @override
  void dispose() {
    _name.dispose();
    _brand.dispose();
    for (final c in _values.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _takePhoto() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.camera, maxWidth: 2000);
    if (!mounted) return;
    if (picked == null) {
      if (_photo == null) Navigator.pop(context);
      return;
    }
    setState(() {
      _photo = File(picked.path);
      _reading = true;
    });
    try {
      final reading = await readNutritionLabel(_photo!);
      if (!mounted) return;
      setState(() {
        _uncertain = reading.uncertain;
        for (final f in nutrientFields) {
          final v = reading.values[f];
          _values[f]!.text = v == null ? '' : _format(v);
        }
      });
    } catch (e) {
      if (mounted) showError(context, "Couldn't read the label: $e. You can type the values instead.");
    } finally {
      if (mounted) setState(() => _reading = false);
    }
  }

  static String _format(double v) => v == v.roundToDouble() ? v.round().toString() : v.toString();

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      double value(String f) => double.parse(_values[f]!.text.replaceAll(',', '.'));
      final product = await ref.read(apiProvider).submitLabel(
            barcode: widget.barcode,
            name: _name.text.trim(),
            brand: _brand.text.trim(),
            kcal: value('kcal_100g'),
            protein: value('protein_100g'),
            carb: value('carb_100g'),
            fat: value('fat_100g'),
            uncertainFields: _uncertain.toList(),
          );
      if (!mounted) return;
      final saved = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => PortionScreen(food: product, date: widget.date, mealType: widget.mealType, entryMethod: 'label'),
        ),
      );
      if (mounted) Navigator.pop(context, saved == true ? true : null);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String? _validate(String field, String? v) {
    final n = double.tryParse((v ?? '').replaceAll(',', '.'));
    if (n == null) return 'Enter a number';
    final max = field == 'kcal_100g' ? 900 : 100;
    if (n < 0 || n > max) return 'Must be between 0 and $max per 100 g';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final amber = Colors.amber.shade100;
    return Scaffold(
      appBar: AppBar(title: const Text('Scan nutrition label')),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          if (_photo != null)
            ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.file(_photo!, height: 180, fit: BoxFit.cover)),
          const SizedBox(height: 12),
          if (_reading) const LinearProgressIndicator(),
          Text('Check every value against the label. Values are per 100 g.',
              style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 16),
          TextFormField(
            controller: _name,
            decoration: const InputDecoration(labelText: 'Product name'),
            validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter the product name' : null,
          ),
          const SizedBox(height: 12),
          TextFormField(controller: _brand, decoration: const InputDecoration(labelText: 'Brand (optional)')),
          const SizedBox(height: 12),
          for (final f in nutrientFields) ...[
            TextFormField(
              controller: _values[f],
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: '${_fieldLabels[f]!.$1} per 100 g',
                suffixText: _fieldLabels[f]!.$2,
                filled: _uncertain.contains(f),
                fillColor: amber,
                helperText: _uncertain.contains(f) ? 'Hard to read, please check' : null,
                prefixIcon: _uncertain.contains(f) ? const Icon(Icons.warning_amber) : null,
              ),
              validator: (v) => _validate(f, v),
            ),
            const SizedBox(height: 12),
          ],
          const Text('Other users will see this product once an admin has checked it.'),
          const SizedBox(height: 16),
          FilledButton(onPressed: _saving || _reading ? null : _submit, child: const Text('Save product')),
          TextButton.icon(onPressed: _reading ? null : _takePhoto, icon: const Icon(Icons.camera_alt), label: const Text('Retake photo')),
        ]),
      ),
    );
  }
}
