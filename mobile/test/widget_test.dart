import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrimitra/models/diary.dart';
import 'package:nutrimitra/models/food.dart';
import 'package:nutrimitra/models/profile.dart';
import 'package:nutrimitra/providers/providers.dart';
import 'package:nutrimitra/screens/auth_gate.dart';
import 'package:nutrimitra/screens/portion_screen.dart';
import 'package:nutrimitra/services/api_client.dart';
import 'package:nutrimitra/services/nutrimitra_api.dart';

/// Records log calls instead of hitting the network.
class FakeApi extends NutriMitraApi {
  FakeApi() : super(ApiClient());

  final logged = <({String meal, double grams, String method})>[];

  @override
  Future<void> addLog({
    required DateTime date,
    required String mealType,
    required String entryMethod,
    required Food food,
    required double grams,
    int? predictionId,
  }) async =>
      logged.add((meal: mealType, grams: grams, method: entryMethod));
}

class SignedOut extends AuthController {
  @override
  Future<UserInfo?> build() async => null;
}

const momo = Food(
  kind: 'dish', id: 6, name: 'Momo (buff)', nameNe: 'मःम', servingG: 200,
  kcal100g: 220, protein100g: 10, carb100g: 25, fat100g: 9,
);

void main() {
  testWidgets('signed-out users see the login screen', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [authProvider.overrideWith(SignedOut.new)],
      child: const MaterialApp(home: AuthGate()),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Log in'), findsOneWidget);

    await tester.tap(find.text('New here? Create an account'));
    await tester.pump();
    expect(find.text('Confirm password'), findsOneWidget);
  });

  testWidgets('portion screen scales nutrition and logs the chosen size', (tester) async {
    final api = FakeApi();
    await tester.pumpWidget(ProviderScope(
      overrides: [apiProvider.overrideWithValue(api)],
      child: MaterialApp(
        home: PortionScreen(food: momo, date: DateTime(2026, 1, 1), mealType: 'lunch', entryMethod: 'photo'),
      ),
    ));

    expect(find.text('440'), findsOneWidget); // regular 200 g = 440 kcal
    await tester.tap(find.text('Large (300 g)'));
    await tester.pump();
    expect(find.text('660'), findsOneWidget);

    await tester.tap(find.text('Add to diary'));
    await tester.pump();
    expect(api.logged.single, (meal: 'lunch', grams: 300.0, method: 'photo'));
  });

  test('meal suggestion follows the time of day', () {
    expect(mealForNow(DateTime(2026, 1, 1, 8)), 'breakfast');
    expect(mealForNow(DateTime(2026, 1, 1, 13)), 'lunch');
    expect(mealForNow(DateTime(2026, 1, 1, 19)), 'dinner');
    expect(mealForNow(DateTime(2026, 1, 1, 23)), 'snack');
    expect(isoDate(DateTime(2026, 3, 7)), '2026-03-07');
  });
}
