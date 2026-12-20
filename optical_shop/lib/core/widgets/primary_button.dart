import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';

/// Reusable primary action button with dark navy background, right arrow icon,
/// loading state, and disabled visual treatment.
class PrimaryButton extends StatelessWidget {
  final String text;
  final VoidCallback? onPressed;
  final bool isLoading;
  final bool enabled;
  final double? width;
  final double height;
  final bool showArrow;

  const PrimaryButton({
    super.key,
    required this.text,
    required this.onPressed,
    this.isLoading = false,
    this.enabled = true,
    this.width,
    this.height = 56.0,
    this.showArrow = true,
  });

  @override
  Widget build(BuildContext context) {
    final isClickable = enabled && !isLoading && onPressed != null;

    return SizedBox(
      width: width ?? double.infinity,
      height: height,
      child: Material(
        color: isClickable ? AppColors.buttonNavy : AppColors.buttonDisabled,
        borderRadius: BorderRadius.circular(12.0),
        child: InkWell(
          onTap: isClickable ? onPressed : null,
          borderRadius: BorderRadius.circular(12.0),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20.0),
            child: isLoading
                ? const Center(
                    child: SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    ),
                  )
                : Stack(
                    alignment: Alignment.center,
                    children: [
                      Center(
                        child: Text(
                          text,
                          style: AppTextStyles.button.copyWith(
                            color: enabled ? Colors.white : Colors.white70,
                          ),
                        ),
                      ),
                      if (showArrow)
                        Positioned(
                          right: 4,
                          child: Icon(
                            Icons.arrow_forward_rounded,
                            size: 20,
                            color: enabled ? Colors.white : Colors.white70,
                          ),
                        ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
