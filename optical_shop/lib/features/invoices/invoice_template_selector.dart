import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../services/pdf_service.dart';

/// Shared segmented selector for switching between Detailed Invoice (with lens power)
/// and Customer Invoice (without lens power).
class InvoiceTemplateSelector extends StatelessWidget {
  final InvoiceTemplate selectedTemplate;
  final ValueChanged<InvoiceTemplate> onChanged;
  final bool enabled;

  const InvoiceTemplateSelector({
    super.key,
    required this.selectedTemplate,
    required this.onChanged,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: InvoiceTemplate.values.map((template) {
          final isSelected = template == selectedTemplate;
          return Expanded(
            child: InkWell(
              onTap: enabled && !isSelected ? () => onChanged(template) : null,
              borderRadius: BorderRadius.circular(8),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: isSelected ? AppColors.accent : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      template.includePrescription
                          ? Icons.visibility_outlined
                          : Icons.receipt_long_outlined,
                      size: 15,
                      color: isSelected ? Colors.white : AppColors.secondaryText,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        template.label,
                        textAlign: TextAlign.center,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                          color: isSelected ? Colors.white : AppColors.primaryText,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
