import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../models/diary.dart';
import '../providers/providers.dart';
import 'barcode_screen.dart';
import 'dish_photo_screen.dart';
import 'label_scan_screen.dart';
import 'search_food_screen.dart';

/// The four ways to add food. Refreshes the diary when something was logged.
Future<void> showAddFoodSheet(BuildContext context, WidgetRef ref, {required DateTime date, required String mealType}) async {
  final screen = await showModalBottomSheet<Widget>(
    context: context,
    showDragHandle: true,
    builder: (sheet) {
      ListTile option(IconData icon, String title, String subtitle, Widget screen) => ListTile(
            leading: Icon(icon),
            title: Text(title),
            subtitle: Text(subtitle),
            onTap: () => Navigator.pop(sheet, screen),
          );
      return SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('Add to ${mealLabel(mealType)}', style: Theme.of(sheet).textTheme.titleMedium),
          const SizedBox(height: 8),
          option(Icons.camera_alt, 'Photo of a dish', 'Recognise a Nepali dish from a photo',
              DishPhotoScreen(date: date, mealType: mealType)),
          option(Icons.qr_code_scanner, 'Scan barcode', 'Packaged products',
              BarcodeScreen(date: date, mealType: mealType)),
          option(Icons.document_scanner, 'Scan nutrition label', 'For products NutriMitra doesn\'t know yet',
              LabelScanScreen(date: date, mealType: mealType)),
          option(Icons.search, 'Search', 'Find a dish or product by name',
              SearchFoodScreen(date: date, mealType: mealType)),
          const SizedBox(height: 8),
        ]),
      );
    },
  );
  if (screen == null || !context.mounted) return;
  final logged = await Navigator.push<Object?>(context, MaterialPageRoute(builder: (_) => screen));
  if (logged != null) refreshDiary(ref);
}
