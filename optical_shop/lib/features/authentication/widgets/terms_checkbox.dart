import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';

/// Reusable Checkbox row for Terms & Conditions and Privacy Policy agreement.
class TermsCheckbox extends StatelessWidget {
  final bool value;
  final ValueChanged<bool?> onChanged;

  const TermsCheckbox({
    super.key,
    required this.value,
    required this.onChanged,
  });

  void _showTermsDialog(BuildContext context, String title, String content) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          title,
          style: AppTextStyles.cardTitle.copyWith(fontSize: 18),
        ),
        content: SingleChildScrollView(
          child: Text(
            content,
            style: AppTextStyles.bodySmall.copyWith(
              color: AppColors.textNavy,
              height: 1.5,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              'Close',
              style: AppTextStyles.link,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(
          width: 22,
          height: 22,
          child: Checkbox(
            value: value,
            onChanged: onChanged,
            activeColor: AppColors.buttonNavy,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(4.0),
            ),
            side: const BorderSide(color: AppColors.inputBorder, width: 1.5),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: RichText(
            text: TextSpan(
              style: AppTextStyles.bodySmall.copyWith(
                color: AppColors.textNavy,
                fontSize: 13,
              ),
              children: [
                const TextSpan(text: 'I agree to the '),
                TextSpan(
                  text: 'Terms & Conditions',
                  style: AppTextStyles.link.copyWith(fontSize: 13),
                  recognizer: TapGestureRecognizer()
                    ..onTap = () {
                      _showTermsDialog(
                        context,
                        'Terms & Conditions',
                        'OptiCare Terms of Service placeholder. Final legal content will be integrated separately.',
                      );
                    },
                ),
                const TextSpan(text: ' and '),
                TextSpan(
                  text: 'Privacy Policy',
                  style: AppTextStyles.link.copyWith(fontSize: 13),
                  recognizer: TapGestureRecognizer()
                    ..onTap = () {
                      _showTermsDialog(
                        context,
                        'Privacy Policy',
                        'OptiCare Privacy Policy placeholder. Final legal content will be integrated separately.',
                      );
                    },
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
