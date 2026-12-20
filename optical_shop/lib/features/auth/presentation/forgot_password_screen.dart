import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/app_logo.dart';
import '../../../core/widgets/cloudflare_turnstile_widget.dart';
import '../../../core/widgets/hidden_scroll_behavior.dart';
import '../../../core/widgets/primary_button.dart';
import '../../authentication/validators/auth_validators.dart';
import '../../authentication/widgets/auth_text_field.dart';
import 'auth_controller.dart';

/// Two-step Forgot Password flow backed by Cloudflare Turnstile + Gmail SMTP OTP.
class ForgotPasswordScreen extends ConsumerStatefulWidget {
  final String? initialEmail;

  const ForgotPasswordScreen({super.key, this.initialEmail});

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _emailFormKey = GlobalKey<FormState>();
  final _resetFormKey = GlobalKey<FormState>();

  late final TextEditingController _emailController;
  final _otpController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _otpSent = false;
  bool _isSubmitting = false;
  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  String? _turnstileToken;

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController(text: widget.initialEmail ?? '');
  }

  @override
  void dispose() {
    _emailController.dispose();
    _otpController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  void _showBanner(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              isError ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded,
              color: Colors.white,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: AppTextStyles.bodySmall.copyWith(color: Colors.white),
              ),
            ),
          ],
        ),
        backgroundColor: isError ? AppColors.error : AppColors.success,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.all(16),
        duration: const Duration(seconds: 4),
      ),
    );
  }

  Future<void> _handleSendOtp() async {
    FocusScope.of(context).unfocus();
    if (!_emailFormKey.currentState!.validate()) return;

    setState(() => _isSubmitting = true);
    final message = await ref
        .read(authControllerProvider.notifier)
        .requestPasswordReset(
          email: _emailController.text.trim(),
          cfTurnstileToken: _turnstileToken,
        );
    if (!mounted) return;
    setState(() => _isSubmitting = false);

    if (message != null) {
      setState(() => _otpSent = true);
      _showBanner(message);
    } else {
      final err = ref.read(authControllerProvider).errorMessage ??
          'Could not send verification code. Please try again.';
      _showBanner(err, isError: true);
    }
  }

  Future<void> _handleResetPassword() async {
    FocusScope.of(context).unfocus();
    if (!_resetFormKey.currentState!.validate()) return;

    setState(() => _isSubmitting = true);
    final message = await ref
        .read(authControllerProvider.notifier)
        .resetPassword(
          email: _emailController.text.trim(),
          otp: _otpController.text.trim(),
          newPassword: _newPasswordController.text,
          cfTurnstileToken: _turnstileToken,
        );
    if (!mounted) return;
    setState(() => _isSubmitting = false);

    if (message != null) {
      _showBanner(message);
      Navigator.pop(context, _emailController.text.trim());
    } else {
      final err = ref.read(authControllerProvider).errorMessage ??
          'Failed to reset password. Please check your verification code.';
      _showBanner(err, isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    IconButton(
                      icon: const Icon(
                        Icons.arrow_back_rounded,
                        color: AppColors.primaryText,
                      ),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: _isSubmitting ? null : () => Navigator.pop(context),
                    ),
                    const SizedBox(height: 16),
                    const AppLogo(iconSize: 56),
                    const SizedBox(height: 24),
                    Text(
                      _otpSent ? 'Reset Your Password' : 'Forgot Password?',
                      style: AppTextStyles.h1.copyWith(
                        fontSize: 24,
                        color: AppColors.primaryText,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _otpSent
                          ? 'Enter the 6-digit code sent to ${_emailController.text.trim()} and choose a new password.'
                          : 'Enter your registered email address and we will send you a 6-digit reset code.',
                      style: AppTextStyles.bodySmall.copyWith(
                        color: AppColors.secondaryText,
                        fontSize: 14,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 24),

                    if (!_otpSent)
                      Form(
                        key: _emailFormKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            AuthTextField(
                              hint: 'Email Address',
                              controller: _emailController,
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.done,
                              prefixIcon: const Icon(Icons.email_outlined),
                              validator: AuthValidators.validateEmail,
                              enabled: !_isSubmitting,
                            ),
                            const SizedBox(height: 18),
                            CloudflareTurnstileWidget(
                              onTokenChanged: (token) {
                                _turnstileToken = token;
                              },
                            ),
                            PrimaryButton(
                              text: 'Send Reset Code',
                              isLoading: _isSubmitting,
                              enabled: !_isSubmitting,
                              onPressed: _handleSendOtp,
                            ),
                          ],
                        ),
                      )
                    else
                      Form(
                        key: _resetFormKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            AuthTextField(
                              hint: '6-Digit Verification Code',
                              controller: _otpController,
                              keyboardType: TextInputType.number,
                              textInputAction: TextInputAction.next,
                              prefixIcon: const Icon(Icons.pin_outlined),
                              enabled: !_isSubmitting,
                              validator: (val) {
                                final trimmed = val?.trim() ?? '';
                                if (!RegExp(r'^\d{6}$').hasMatch(trimmed)) {
                                  return 'Enter the 6-digit code from your email.';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 14),
                            AuthTextField(
                              hint: 'New Password',
                              controller: _newPasswordController,
                              obscureText: _obscurePassword,
                              textInputAction: TextInputAction.next,
                              prefixIcon: const Icon(Icons.lock_outline_rounded),
                              enabled: !_isSubmitting,
                              suffixIcon: IconButton(
                                icon: Icon(
                                  _obscurePassword
                                      ? Icons.visibility_off_outlined
                                      : Icons.visibility_outlined,
                                ),
                                onPressed: () {
                                  setState(() => _obscurePassword = !_obscurePassword);
                                },
                              ),
                              validator: AuthValidators.validatePassword,
                            ),
                            const SizedBox(height: 14),
                            AuthTextField(
                              hint: 'Confirm New Password',
                              controller: _confirmPasswordController,
                              obscureText: _obscureConfirm,
                              textInputAction: TextInputAction.done,
                              prefixIcon: const Icon(Icons.lock_outline_rounded),
                              enabled: !_isSubmitting,
                              suffixIcon: IconButton(
                                icon: Icon(
                                  _obscureConfirm
                                      ? Icons.visibility_off_outlined
                                      : Icons.visibility_outlined,
                                ),
                                onPressed: () {
                                  setState(() => _obscureConfirm = !_obscureConfirm);
                                },
                              ),
                              validator: (val) => AuthValidators.validateConfirmPassword(
                                val,
                                _newPasswordController.text,
                              ),
                            ),
                            const SizedBox(height: 18),
                            CloudflareTurnstileWidget(
                              onTokenChanged: (token) {
                                _turnstileToken = token;
                              },
                            ),
                            PrimaryButton(
                              text: 'Reset Password',
                              isLoading: _isSubmitting,
                              enabled: !_isSubmitting,
                              onPressed: _handleResetPassword,
                            ),
                            const SizedBox(height: 14),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                TextButton(
                                  onPressed: _isSubmitting
                                      ? null
                                      : () => setState(() => _otpSent = false),
                                  child: Text('Change Email', style: AppTextStyles.link),
                                ),
                                TextButton(
                                  onPressed: _isSubmitting ? null : _handleSendOtp,
                                  child: Text('Resend Code', style: AppTextStyles.link),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
