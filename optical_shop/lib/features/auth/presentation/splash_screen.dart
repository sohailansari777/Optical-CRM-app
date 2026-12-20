import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../app/router.dart';
import '../../../core/config/app_config.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/app_logo.dart';
import '../../../core/widgets/primary_button.dart';
import 'auth_controller.dart';

/// App launch splash and authentication verification screen.
/// 
/// Responsibilities:
/// 1. Initialize hardware-backed secure storage.
/// 2. Check for active refresh tokens.
/// 3. Verify / rotate session with backend.
/// 4. Route cleanly to [Dashboard] (valid session) or [Login] (no session).
/// 5. Provide graceful retry UX if backend is temporarily unreachable.
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  @override
  void initState() {
    super.initState();
    // Schedule async initialization check outside the widget build method
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _startSessionCheck();
    });
  }

  void _startSessionCheck() {
    ref.read(authControllerProvider.notifier).checkInitialSession();
  }

  @override
  Widget build(BuildContext context) {
    // Listen for auth state transitions to perform navigation safely
    ref.listen<AuthState>(authControllerProvider, (previous, next) {
      if (!mounted) return;

      if (next.status == AuthStatus.authenticated) {
        Navigator.pushReplacementNamed(context, AppRoutes.dashboard);
      } else if (next.status == AuthStatus.unauthenticated) {
        Navigator.pushReplacementNamed(context, AppRoutes.login);
      }
    });

    final authState = ref.watch(authControllerProvider);
    final isNetworkError = authState.hasNetworkError;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Spacer(flex: 2),

                // Brand Logo & Typography
                const AppLogo(iconSize: 64),

                const SizedBox(height: 36),

                if (!isNetworkError) ...[
                  // Polished Loading Spinner
                  const SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.8,
                      valueColor: AlwaysStoppedAnimation<Color>(AppColors.accent),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'Loading...',
                    style: AppTextStyles.bodySmall.copyWith(
                      color: AppColors.secondaryText,
                      fontSize: 13,
                    ),
                  ),
                ] else ...[
                  // Network / Server Disconnected UI
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.error.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.cloud_off_rounded,
                      color: AppColors.error,
                      size: 32,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Unable to reach server',
                    style: AppTextStyles.h2.copyWith(
                      color: AppColors.primaryText,
                      fontSize: 18,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    authState.errorMessage ??
                        'Could not connect to OptiManager backend. Ensure the backend is running.',
                    textAlign: TextAlign.center,
                    style: AppTextStyles.bodySmall.copyWith(
                      color: AppColors.secondaryText,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Text(
                      'Target URL: ${AppConfig.apiBaseUrl}',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                        color: AppColors.mutedText,
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: 180,
                    child: PrimaryButton(
                      text: 'Retry Connection',
                      isLoading: authState.isRetrying,
                      onPressed: () {
                        ref.read(authControllerProvider.notifier).retrySessionCheck();
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: () {
                      Navigator.pushReplacementNamed(context, AppRoutes.login);
                    },
                    child: Text(
                      'Proceed to Login Screen',
                      style: AppTextStyles.link.copyWith(fontSize: 13),
                    ),
                  ),
                ],

                const Spacer(flex: 3),

                // App version footer
                Text(
                  'OptiManager v${AppConfig.appVersion}',
                  style: AppTextStyles.caption.copyWith(
                    color: AppColors.mutedText,
                    fontSize: 11,
                  ),
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
