import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'core/app_theme.dart';
import 'features/auth/login_screen.dart';
import 'features/home/main_shell.dart';
import 'providers/app_providers.dart';
import 'shared/widgets/kinetic_logo.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: Nhom8HairStudioApp()));
}

class Nhom8HairStudioApp extends StatelessWidget {
  const Nhom8HairStudioApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'NHOM8 HAIR STUDIO',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.build(),
      home: const _AuthGate(),
    );
  }
}

class _AuthGate extends ConsumerStatefulWidget {
  const _AuthGate();

  @override
  ConsumerState<_AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends ConsumerState<_AuthGate> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(authProvider.notifier).bootstrap());
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);

    switch (auth.phase) {
      case AuthPhase.bootstrapping:
        return const Scaffold(
          backgroundColor: AppColors.warmIvory,
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                KineticLogo(),
                SizedBox(height: 18),
                SizedBox(
                  width: 26,
                  height: 26,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.6,
                    color: AppColors.cobaltBlue,
                  ),
                ),
              ],
            ),
          ),
        );
      case AuthPhase.authenticated:
        return const MainShell();
      case AuthPhase.unauthenticated:
        return const LoginScreen();
    }
  }
}
