import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../app/router.dart';
import '../../../core/config/app_config.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/app_logo.dart';
import '../../../core/widgets/cloudflare_turnstile_widget.dart';
import '../../../core/widgets/google_icon.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/hidden_scroll_behavior.dart';
import '../../authentication/validators/auth_validators.dart';
import '../../authentication/widgets/auth_text_field.dart';
import '../../../providers/app_state_provider.dart';
import 'auth_controller.dart';

/// Commercial, sellable Login Screen for OptiManager.
/// 
/// Authenticates shopkeepers against their dedicated backend installation
/// using Google Sign-In with Firebase Authentication or verified email/password.
/// No MongoDB URI, JWT secrets, or setup keys are requested or exposed.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _obscurePassword = true;
  bool _rememberMe = false;
  String? _turnstileToken;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      final client = ref.read(apiClientProvider);
      ref.read(appStateProvider.notifier).fetchPublicBranding(client);
    });
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleGoogleSignIn() async {
    if (ref.read(authControllerProvider).isAuthenticating) return;
    FocusScope.of(context).unfocus();

    final success = await ref.read(authControllerProvider.notifier).signInWithGoogle(
          cfTurnstileToken: _turnstileToken,
        );

    if (!mounted) return;

    final authState = ref.read(authControllerProvider);

    if (success) {
      Navigator.pushNamedAndRemoveUntil(
        context,
        AppRoutes.dashboard,
        (route) => false,
      );
    } else if (authState.isUnauthorizedAccount) {
      Navigator.pushNamed(context, AppRoutes.accessDenied);
    } else if (authState.errorMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.error_outline_rounded, color: Colors.white, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  authState.errorMessage!,
                  style: AppTextStyles.bodySmall.copyWith(color: Colors.white),
                ),
              ),
            ],
          ),
          backgroundColor: AppColors.error,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          margin: const EdgeInsets.all(16),
          duration: const Duration(seconds: 4),
        ),
      );
    }
  }

  Future<void> _handleLogin() async {
    FocusScope.of(context).unfocus();

    if (!_formKey.currentState!.validate()) {
      return;
    }

    final email = _emailController.text.trim();
    final password = _passwordController.text;

    final success = await ref.read(authControllerProvider.notifier).login(
          email: email,
          password: password,
          cfTurnstileToken: _turnstileToken,
        );

    if (!mounted) return;

    if (success) {
      // Clear navigation stack and open Dashboard
      Navigator.pushNamedAndRemoveUntil(
        context,
        AppRoutes.dashboard,
        (route) => false,
      );
    } else {
      final errorMessage = ref.read(authControllerProvider).errorMessage ??
          'Invalid credentials or server unreachable.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.error_outline_rounded, color: Colors.white, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  errorMessage,
                  style: AppTextStyles.bodySmall.copyWith(color: Colors.white),
                ),
              ),
            ],
          ),
          backgroundColor: AppColors.error,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          margin: const EdgeInsets.all(16),
          duration: const Duration(seconds: 4),
        ),
      );
    }
  }


  Future<void> _openForgotPassword() async {
    final updatedEmail = await Navigator.pushNamed(
      context,
      AppRoutes.forgotPassword,
      arguments: _emailController.text.trim(),
    );
    if (updatedEmail is String && updatedEmail.isNotEmpty && mounted) {
      _emailController.text = updatedEmail;
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);
    final isLoading = authState.isAuthenticating;

    final mediaQuery = MediaQuery.of(context);
    final screenWidth = mediaQuery.size.width;
    final isTablet = screenWidth >= 600;

    return Scaffold(
      backgroundColor: AppColors.background,
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: Center(
          child: ScrollConfiguration(
            behavior: const HiddenScrollBehavior(),
            child: SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              padding: EdgeInsets.symmetric(
                horizontal: isTablet ? 32.0 : 24.0,
                vertical: 24.0,
              ),
            child: Container(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Brand Logo
                    const AppLogo(iconSize: 64),

                    const SizedBox(height: 32),

                    // Title & Subtitle
                    Text(
                      'Welcome Back!',
                      style: AppTextStyles.h1.copyWith(
                        fontSize: 26,
                        color: AppColors.primaryText,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Sign in as Owner (Google) or Staff / Manager (Email)',
                      style: AppTextStyles.bodySmall.copyWith(
                        color: AppColors.secondaryText,
                        fontSize: 13.5,
                      ),
                    ),

                    const SizedBox(height: 24),

                    // Google Sign-In Primary Button
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          backgroundColor: AppColors.surface,
                          foregroundColor: AppColors.primaryText,
                          side: const BorderSide(color: AppColors.border, width: 1.2),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          elevation: 0,
                        ),
                        onPressed: isLoading ? null : _handleGoogleSignIn,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const GoogleIcon(size: 20),
                            const SizedBox(width: 12),
                            Text(
                              'Continue with Google',
                              style: AppTextStyles.body.copyWith(
                                fontWeight: FontWeight.w600,
                                color: AppColors.primaryText,
                              ),
                            ),
                          ],
                        ),
                      ),

                    ),

                    const SizedBox(height: 20),

                    // Visual Divider
                    Row(
                      children: [
                        const Expanded(child: Divider(color: AppColors.border)),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          child: Text(
                            'Staff & Manager email login',
                            style: AppTextStyles.caption.copyWith(
                              color: AppColors.secondaryText,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        const Expanded(child: Divider(color: AppColors.border)),
                      ],
                    ),

                    const SizedBox(height: 20),

                    // Email Field
                    AuthTextField(
                      hint: 'Email Address',

                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      prefixIcon: const Icon(Icons.email_outlined),
                      validator: AuthValidators.validateEmail,
                      enabled: !isLoading,
                    ),

                    const SizedBox(height: 16),

                    // Password Input
                    AuthTextField(
                      hint: 'Enter your password',
                      controller: _passwordController,
                      obscureText: _obscurePassword,
                      textInputAction: TextInputAction.done,
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                      enabled: !isLoading,
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscurePassword
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                        ),
                        onPressed: () {
                          setState(() {
                            _obscurePassword = !_obscurePassword;
                          });
                        },
                      ),
                      validator: (val) {
                        if (val == null || val.trim().isEmpty) {
                          return 'Password is required.';
                        }
                        return null;
                      },
                    ),

                    const SizedBox(height: 14),

                    // Remember Me & Forgot Password Row
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 22,
                              height: 22,
                              child: Checkbox(
                                value: _rememberMe,
                                onChanged: isLoading
                                    ? null
                                    : (val) {
                                        setState(() {
                                          _rememberMe = val ?? false;
                                        });
                                      },
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Remember me',
                              style: AppTextStyles.bodySmall.copyWith(
                                color: AppColors.primaryText,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                        GestureDetector(
                          onTap: isLoading ? null : _openForgotPassword,
                          child: Text(
                            'Forgot Password?',
                            style: AppTextStyles.link,
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 18),

                    CloudflareTurnstileWidget(
                      onTokenChanged: (token) {
                        _turnstileToken = token;
                      },
                    ),

                    const SizedBox(height: 6),

                    // Login Action Button
                    PrimaryButton(
                      text: 'Sign In',
                      isLoading: isLoading,
                      enabled: !isLoading,
                      onPressed: _handleLogin,
                    ),

                    const SizedBox(height: 24),

                    // Version stamp
                    Center(
                      child: Text(
                        '${AppConfig.appName} v${AppConfig.appVersion}',
                        style: AppTextStyles.caption.copyWith(
                          color: AppColors.mutedText,
                          fontSize: 11,
                        ),
                      ),
                    ),

                    const SizedBox(height: 16),
                  ],
                ),
              ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
