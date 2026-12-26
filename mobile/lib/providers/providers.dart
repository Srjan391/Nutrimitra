import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/diary.dart';
import '../models/profile.dart';
import '../services/api_client.dart';
import '../services/dish_classifier.dart';
import '../services/nutrimitra_api.dart';

final apiProvider = Provider<NutriMitraApi>((ref) => NutriMitraApi(ApiClient()));

final dishClassifierProvider = Provider<DishClassifier>((ref) {
  final classifier = DishClassifier();
  ref.onDispose(classifier.close);
  return classifier;
});

/// The signed-in user, or null when signed out.
class AuthController extends AsyncNotifier<UserInfo?> {
  NutriMitraApi get _api => ref.read(apiProvider);

  @override
  Future<UserInfo?> build() async {
    if (!await _api.client.loadToken()) return null;
    try {
      return await _api.me();
    } on ApiException catch (e) {
      // Expired or revoked token: sign out. Other errors (e.g. no network) are shown to the user.
      if (e.statusCode == 401) {
        await _api.client.clearToken();
        return null;
      }
      rethrow;
    }
  }

  Future<void> login(String email, String password) async {
    await _api.login(email, password);
    state = AsyncData(await _api.me());
  }

  Future<void> register(String email, String password) async {
    await _api.register(email, password);
    state = AsyncData(await _api.me());
  }

  Future<void> refreshUser() async => state = AsyncData(await _api.me());

  Future<void> logout() async {
    await _api.client.clearToken();
    state = const AsyncData(null);
  }
}

final authProvider = AsyncNotifierProvider<AuthController, UserInfo?>(AuthController.new);

final profileProvider = FutureProvider<ProfileWithTarget>((ref) => ref.watch(apiProvider).profile());

final summaryProvider = FutureProvider.family<DaySummary, DateTime>((ref, day) => ref.watch(apiProvider).summary(day));

final historyProvider = FutureProvider.family<History, int>((ref, days) => ref.watch(apiProvider).history(days));

final weightsProvider = FutureProvider<WeightHistory>((ref) => ref.watch(apiProvider).weights());

final recentFoodsProvider = FutureProvider((ref) => ref.watch(apiProvider).recent());

/// Call after anything that changes the diary so every screen shows fresh numbers.
void refreshDiary(WidgetRef ref) {
  ref.invalidate(summaryProvider);
  ref.invalidate(historyProvider);
  ref.invalidate(recentFoodsProvider);
}
