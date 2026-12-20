import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';

/// Password requirement evaluation helper class.
class PasswordRequirements {
  final bool hasMinLength;
  final bool hasLettersAndNumbers;
  final bool hasSpecialChar;

  const PasswordRequirements({
    required this.hasMinLength,
    required this.hasLettersAndNumbers,
    required this.hasSpecialChar,
  });

  bool get isAllValid => hasMinLength && hasLettersAndNumbers && hasSpecialChar;

  factory PasswordRequirements.evaluate(String password) {
    final hasMinLength = password.length >= 8;
    final hasLetters = password.contains(RegExp(r'[a-zA-Z]'));
    final hasDigits = password.contains(RegExp(r'[0-9]'));
    final hasLettersAndNumbers = hasLetters && hasDigits;
    final hasSpecialChar = password.contains(RegExp(r'[!@#$%^&*(),.?":{}|<>]'));

    return PasswordRequirements(
      hasMinLength: hasMinLength,
      hasLettersAndNumbers: hasLettersAndNumbers,
      hasSpecialChar: hasSpecialChar,
    );
  }
}

/// Reusable information card displaying live password requirement checks.
class PasswordRequirementCard extends StatelessWidget {
  final PasswordRequirements requirements;

  const PasswordRequirementCard({
    super.key,
    required this.requirements,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16.0),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(14.0),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Password must contain:',
            style: AppTextStyles.cardTitle,
          ),
          const SizedBox(height: 10),
          _RequirementRow(
            isValid: requirements.hasMinLength,
            text: 'At least 8 characters',
          ),
          const SizedBox(height: 6),
          _RequirementRow(
            isValid: requirements.hasLettersAndNumbers,
            text: 'A combination of letters and numbers',
          ),
          const SizedBox(height: 6),
          _RequirementRow(
            isValid: requirements.hasSpecialChar,
            text: 'A special character (e.g. ! @ # \$)',
          ),
        ],
      ),
    );
  }
}

class _RequirementRow extends StatelessWidget {
  final bool isValid;
  final String text;

  const _RequirementRow({
    required this.isValid,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(
          isValid ? Icons.check_rounded : Icons.radio_button_unchecked_rounded,
          size: 16,
          color: isValid ? AppColors.textNavy : AppColors.mutedText,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: isValid
                ? AppTextStyles.requirementTextValid
                : AppTextStyles.requirementText,
          ),
        ),
      ],
    );
  }
}
