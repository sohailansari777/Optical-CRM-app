import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../app/router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/cloudflare_turnstile_widget.dart';
import '../../../core/widgets/google_icon.dart';
import '../../../core/widgets/hidden_scroll_behavior.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../providers/app_state_provider.dart';
import '../../auth/presentation/auth_controller.dart';
import '../validators/auth_validators.dart';
import '../widgets/app_logo.dart';
import '../widgets/auth_footer.dart';
import '../widgets/auth_text_field.dart';
import '../widgets/password_requirement_card.dart';
import '../widgets/terms_checkbox.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();

  final _fullNameController = TextEditingController();
  final _shopNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _mobileController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _agreedToTerms = false;
  bool _isLoading = false;
  String? _turnstileToken;

  PasswordRequirements _passwordRequirements = const PasswordRequirements(
    hasMinLength: false,
    hasLettersAndNumbers: false,
    hasSpecialChar: false,
  );

  @override
  void initState() {
    super.initState();
    _passwordController.addListener(_onPasswordChanged);
    Future.microtask(() {
      final client = ref.read(apiClientProvider);
      ref.read(appStateProvider.notifier).fetchPublicBranding(client);
    });
  }

  void _onPasswordChanged() {
    setState(() {
      _passwordRequirements = PasswordRequirements.evaluate(_passwordController.text);
    });
  }

  @override
  void dispose() {
    _passwordController.removeListener(_onPasswordChanged);
    _fullNameController.dispose();
    _shopNameController.dispose();
    _emailController.dispose();
    _mobileController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  bool get _isFormValid {
    final hasFullName = _fullNameController.text.trim().isNotEmpty;
    final hasShopName = _shopNameController.text.trim().isNotEmpty;
    final hasEmail = _emailController.text.trim().isNotEmpty;
    final hasMobile = _mobileController.text.trim().isNotEmpty;
    final passwordsMatch =
        _passwordController.text.isNotEmpty &&
        _passwordController.text == _confirmPasswordController.text;

    return hasFullName &&
        hasShopName &&
        hasEmail &&
        hasMobile &&
        _passwordRequirements.isAllValid &&
        passwordsMatch &&
        _agreedToTerms;
  }

  void _handleRegister() async {
    FocusScope.of(context).unfocus();

    if (!_formKey.currentState!.validate()) {
      return;
    }

    if (!_agreedToTerms) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please accept the Terms & Conditions to proceed.'),
          backgroundColor: AppColors.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() {
      _isLoading = true;
    });

    final success = await ref.read(authControllerProvider.notifier).register(
          fullName: _fullNameController.text.trim(),
          shopName: _shopNameController.text.trim(),
          email: _emailController.text.trim(),
          password: _passwordController.text,
          mobile: _mobileController.text.trim(),
          cfTurnstileToken: _turnstileToken,
        );

    if (!mounted) return;

    setState(() {
      _isLoading = false;
    });

    if (success) {
      Navigator.pushNamedAndRemoveUntil(
        context,
        AppRoutes.dashboard,
        (route) => false,
      );
    } else {
      final errorMessage = ref.read(authControllerProvider).errorMessage ??
          'Registration failed. Please check your credentials or network and try again.';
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

  Future<void> _handleGoogleRegister() async {
    if (ref.read(authControllerProvider).isAuthenticating) return;
    FocusScope.of(context).unfocus();
    final success = await ref.read(authControllerProvider.notifier).signInWithGoogle(
          cfTurnstileToken: _turnstileToken,
        );
    if (!mounted) return;
    if (success) {
      Navigator.pushNamedAndRemoveUntil(
        context,
        AppRoutes.dashboard,
        (route) => false,
      );
    } else {
      final authState = ref.read(authControllerProvider);
      if (authState.isUnauthorizedAccount) {
        Navigator.pushNamed(context, AppRoutes.accessDenied);
      } else {
        final errorMessage = authState.errorMessage;
        if (errorMessage != null && errorMessage.isNotEmpty) {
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
  }
}

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);
    final isAuthenticating = authState.isAuthenticating || _isLoading;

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
                vertical: 16.0,
              ),
              child: Container(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Form(
                  key: _formKey,
                  onChanged: () => setState(() {}),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Top Navigation Row (Back Button ONLY)
                    Row(
                      children: [
                        IconButton(
                          icon: const Icon(
                            Icons.arrow_back_rounded,
                            color: AppColors.textNavy,
                            size: 24,
                          ),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          onPressed: () {
                            if (Navigator.canPop(context)) {
                              Navigator.pop(context);
                            } else {
                              Navigator.pushReplacementNamed(context, '/login');
                            }
                          },
                        ),
                      ],
                    ),

                    const SizedBox(height: 16),

                    // OptiCare Brand Logo
                    const AppLogo(iconSize: 58),

                    const SizedBox(height: 24),

                    // Title & Subtitle
                    Text(
                      'Create Your Account',
                      style: AppTextStyles.heading1.copyWith(fontSize: 26),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Start managing your optical shop from one place',
                      style: AppTextStyles.subtitle.copyWith(fontSize: 14),
                    ),

                    const SizedBox(height: 20),

                    // Continue with Google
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
                        onPressed: isAuthenticating ? null : _handleGoogleRegister,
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
                            'Or create shop with email',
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

                    // 1. Full Name Field
                    AuthTextField(
                      hint: 'Full Name',
                      controller: _fullNameController,
                      keyboardType: TextInputType.name,
                      textInputAction: TextInputAction.next,
                      prefixIcon: const Icon(Icons.person_outline_rounded),
                      validator: AuthValidators.validateFullName,
                    ),

                    const SizedBox(height: 14),

                    // 2. Shop Name Field
                    AuthTextField(
                      hint: 'Shop Name',
                      controller: _shopNameController,
                      keyboardType: TextInputType.text,
                      textInputAction: TextInputAction.next,
                      prefixIcon: const Icon(Icons.storefront_outlined),
                      validator: AuthValidators.validateShopName,
                    ),

                    const SizedBox(height: 14),

                    // 3. Email Address Field
                    AuthTextField(
                      hint: 'Email Address',
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      prefixIcon: const Icon(Icons.email_outlined),
                      validator: AuthValidators.validateEmail,
                    ),

                    const SizedBox(height: 14),

                    // 4. Mobile Number Field
                    AuthTextField(
                      hint: 'Mobile Number',
                      controller: _mobileController,
                      keyboardType: TextInputType.phone,
                      textInputAction: TextInputAction.next,
                      prefixIcon: const Icon(Icons.phone_outlined),
                      validator: AuthValidators.validateMobile,
                    ),

                    const SizedBox(height: 14),

                    // 5. Create Password Field
                    AuthTextField(
                      hint: 'Create Password',
                      controller: _passwordController,
                      obscureText: _obscurePassword,
                      textInputAction: TextInputAction.next,
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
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
                      validator: AuthValidators.validatePassword,
                    ),

                    const SizedBox(height: 14),

                    // 6. Confirm Password Field
                    AuthTextField(
                      hint: 'Confirm Password',
                      controller: _confirmPasswordController,
                      obscureText: _obscureConfirmPassword,
                      textInputAction: TextInputAction.done,
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscureConfirmPassword
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                        ),
                        onPressed: () {
                          setState(() {
                            _obscureConfirmPassword = !_obscureConfirmPassword;
                          });
                        },
                      ),
                      validator: (val) => AuthValidators.validateConfirmPassword(
                        val,
                        _passwordController.text,
                      ),
                    ),

                    const SizedBox(height: 18),

                    // Password Requirement Card
                    PasswordRequirementCard(
                      requirements: _passwordRequirements,
                    ),

                    const SizedBox(height: 18),

                    // Terms & Conditions Checkbox
                    TermsCheckbox(
                      value: _agreedToTerms,
                      onChanged: (val) {
                        setState(() {
                          _agreedToTerms = val ?? false;
                        });
                      },
                    ),

                    const SizedBox(height: 18),

                    CloudflareTurnstileWidget(
                      onTokenChanged: (token) {
                        _turnstileToken = token;
                      },
                    ),

                    const SizedBox(height: 6),

                    // Register Action Button
                    PrimaryButton(
                      text: 'Create Account',
                      isLoading: isAuthenticating,
                      enabled: _isFormValid && !isAuthenticating,
                      onPressed: _handleRegister,
                    ),

                    const SizedBox(height: 24),

                    // Bottom Account Navigation (Already have an account? Login)
                    AuthFooter(
                      promptText: 'Already have an account?',
                      actionText: 'Login',
                      onActionTap: () {
                        Navigator.pushReplacementNamed(context, '/login');
                      },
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
