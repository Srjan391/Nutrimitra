import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../providers/providers.dart';
import '../widgets/common.dart';
import 'home_shell.dart';
import 'login_screen.dart';
import 'profile_screen.dart';

/// Decides what to show: login, first-time profile setup, or the app.
class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref.watch(authProvider).when(
          loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
          error: (e, _) => Scaffold(body: ErrorRetry(error: e, onRetry: () => ref.invalidate(authProvider))),
          data: (user) {
            if (user == null) return const LoginScreen();
            if (!user.hasProfile) return const ProfileScreen(firstTime: true);
            return const HomeShell();
          },
        );
  }
}
