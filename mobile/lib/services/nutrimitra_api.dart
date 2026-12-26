import '../models/diary.dart';
import '../models/food.dart';
import '../models/profile.dart';
import 'api_client.dart';

class PredictionGuess {
  const PredictionGuess({required this.label, required this.confidence, required this.dish});

  final String label;
  final double confidence;
  final Food? dish; // null if no dish in the database has this model label
}

class PredictionResult {
  const PredictionResult({required this.id, required this.goToSearch, required this.guesses});

  final int id;
  final bool goToSearch;
  final List<PredictionGuess> guesses;
}

/// Typed calls to every backend endpoint the app uses.
class NutriMitraApi {
  NutriMitraApi(this.client);

  final ApiClient client;

  // --- auth & profile ---

  Future<void> register(String email, String password) async {
    final res = await client.post('/auth/register', {'email': email, 'password': password});
    await client.saveToken(res['access_token'] as String);
  }

  Future<void> login(String email, String password) async {
    final res = await client.post('/auth/login', {'email': email, 'password': password});
    await client.saveToken(res['access_token'] as String);
  }

  Future<UserInfo> me() async => UserInfo.fromJson(await client.get('/auth/me') as Map<String, dynamic>);

  Future<ProfileWithTarget> profile() async =>
      ProfileWithTarget.fromJson(await client.get('/profile') as Map<String, dynamic>);

  Future<ProfileWithTarget> saveProfile(Profile p) async =>
      ProfileWithTarget.fromJson(await client.put('/profile', p.toJson()) as Map<String, dynamic>);

  // --- foods ---

  Future<List<Food>> search(String query) async =>
      _foods(await client.get('/foods/search', query: {'q': query}));

  Future<List<Food>> recent() async => _foods(await client.get('/foods/recent'));

  /// Null when neither NutriMitra nor Open Food Facts knows the barcode.
  Future<Food?> productByBarcode(String barcode) async {
    try {
      return Food.fromJson(await client.get('/products/barcode/${Uri.encodeComponent(barcode)}') as Map<String, dynamic>);
    } on ApiException catch (e) {
      if (e.isNotFound) return null;
      rethrow;
    }
  }

  Future<Food> submitLabel({
    String? barcode,
    required String name,
    required String brand,
    required double kcal,
    required double protein,
    required double carb,
    required double fat,
    required List<String> uncertainFields,
  }) async =>
      Food.fromJson(await client.post('/products/label', {
        'barcode': barcode,
        'name': name,
        'brand': brand,
        'kcal_100g': kcal,
        'protein_100g': protein,
        'carb_100g': carb,
        'fat_100g': fat,
        'uncertain_fields': uncertainFields,
      }) as Map<String, dynamic>);

  // --- dish photo ---

  Future<PredictionResult> recordPrediction(List<({String label, double confidence})> guesses) async {
    final res = await client.post('/predictions', {
      'guesses': [for (final g in guesses) {'label': g.label, 'confidence': g.confidence}],
    }) as Map<String, dynamic>;
    return PredictionResult(
      id: res['id'] as int,
      goToSearch: res['action'] == 'search',
      guesses: [
        for (final g in res['guesses'] as List)
          PredictionGuess(
            label: g['label'] as String,
            confidence: (g['confidence'] as num).toDouble(),
            dish: g['dish'] == null ? null : Food.fromJson(g['dish'] as Map<String, dynamic>),
          ),
      ],
    );
  }

  /// [dishId] is the dish the photo really showed; null if the user gave up on the photo.
  Future<void> resolvePrediction(int predictionId, int? dishId) =>
      client.post('/predictions/$predictionId/resolve', {'dish_id': dishId});

  // --- diary ---

  Future<void> addLog({
    required DateTime date,
    required String mealType,
    required String entryMethod,
    required Food food,
    required double grams,
    int? predictionId,
  }) =>
      client.post('/logs', {
        'log_date': isoDate(date),
        'meal_type': mealType,
        'entry_method': entryMethod,
        'grams': grams,
        if (food.isDish) 'dish_id': food.id else 'product_id': food.id,
        'prediction_id': predictionId,
      });

  Future<void> deleteLog(int id) => client.delete('/logs/$id');

  Future<DaySummary> summary(DateTime date) async =>
      DaySummary.fromJson(await client.get('/summary', query: {'date': isoDate(date)}) as Map<String, dynamic>);

  Future<History> history(int days) async =>
      History.fromJson(await client.get('/history', query: {'days': '$days'}) as Map<String, dynamic>);

  // --- weight ---

  Future<WeightHistory> weights() async => WeightHistory.fromJson(await client.get('/weights') as Map<String, dynamic>);

  Future<void> addWeight(double kg) => client.post('/weights', {'weight_kg': kg});

  static List<Food> _foods(dynamic list) => [for (final f in list as List) Food.fromJson(f as Map<String, dynamic>)];
}
