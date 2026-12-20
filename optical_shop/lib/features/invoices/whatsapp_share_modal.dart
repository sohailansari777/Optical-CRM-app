import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/app_state_provider.dart';
import '../../data/models/order_model.dart';
import '../../services/pdf_service.dart';
import '../../services/whatsapp_share_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/regional_formatter.dart';
import 'invoice_template_selector.dart';
import 'pdf_invoice_modal.dart';

class WhatsAppShareModal extends ConsumerStatefulWidget {
  final OrderModel order;
  final Uint8List? existingPdfBytes;
  final InvoiceTemplate initialTemplate;
  final VoidCallback? onShareCompleted;

  const WhatsAppShareModal({
    super.key,
    required this.order,
    this.existingPdfBytes,
    this.initialTemplate = InvoiceTemplate.detailed,
    this.onShareCompleted,
  });

  @override
  ConsumerState<WhatsAppShareModal> createState() => _WhatsAppShareModalState();
}

class _WhatsAppShareModalState extends ConsumerState<WhatsAppShareModal> {
  late TextEditingController _phoneCtrl;
  late TextEditingController _messageCtrl;
  late InvoiceTemplate _selectedTemplate;

  Uint8List? _cachedPdfBytes;
  bool _isLoadingPdf = true;
  String? _pdfError;
  bool _isSharing = false;
  bool _isOpeningChat = false;
  String? _statusBannerText;
  Color _statusBannerColor = AppColors.info;

  static const Color _whatsAppGreen = Color(0xFF25D366);
  static const Color _whatsAppDark = Color(0xFF128C7E);

  @override
  void initState() {
    super.initState();
    final appState = ref.read(appStateProvider);
    final shop = appState.shopProfile;

    // 1. Retrieve customer phone from order; fallback to saved customer record if empty
    String resolvedPhone = widget.order.customerPhone.trim();
    if (resolvedPhone.isEmpty && widget.order.customerId.isNotEmpty) {
      try {
        final matchedCustomer = appState.customers.firstWhere(
          (c) => c.id == widget.order.customerId,
        );
        if (matchedCustomer.whatsApp.trim().isNotEmpty) {
          resolvedPhone = matchedCustomer.whatsApp.trim();
        } else if (matchedCustomer.phone.trim().isNotEmpty) {
          resolvedPhone = matchedCustomer.phone.trim();
        }
      } catch (_) {
        // Customer not found in local cache
      }
    }

    _phoneCtrl = TextEditingController(text: resolvedPhone);
    _messageCtrl = TextEditingController(
      text: WhatsAppShareService.buildMessage(shop: shop, order: widget.order),
    );
    _selectedTemplate = widget.initialTemplate;

    // 2. Reuse already-generated PDF bytes if provided, else load & verify
    if (widget.existingPdfBytes != null && WhatsAppShareService.verifyPdfBytes(widget.existingPdfBytes)) {
      _cachedPdfBytes = widget.existingPdfBytes;
      _isLoadingPdf = false;
    } else {
      _loadAndVerifyPdf();
    }
  }

  @override
  void dispose() {
    _phoneCtrl.dispose();
    _messageCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAndVerifyPdf() async {
    setState(() {
      _isLoadingPdf = true;
      _pdfError = null;
    });

    try {
      final shop = ref.read(appStateProvider).shopProfile;
      final bytes = await WhatsAppShareService.getExistingInvoicePdf(
        shop: shop,
        order: widget.order,
        template: _selectedTemplate,
      );

      if (mounted) {
        setState(() {
          _cachedPdfBytes = bytes;
          _isLoadingPdf = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _pdfError = 'Could not load existing invoice PDF: ${e.toString()}';
          _isLoadingPdf = false;
        });
      }
    }
  }

  void _resetToDefaultMessage() {
    final shop = ref.read(appStateProvider).shopProfile;
    setState(() {
      _messageCtrl.text = WhatsAppShareService.buildMessage(shop: shop, order: widget.order);
    });
  }

  Future<void> _handleShareViaNative() async {
    if (_isSharing || _isOpeningChat) return;

    if (_cachedPdfBytes == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Invoice PDF is not ready yet. Please wait...'),
          backgroundColor: AppColors.warning,
        ),
      );
      return;
    }

    setState(() => _isSharing = true);

    try {
      final shop = ref.read(appStateProvider).shopProfile;
      final box = context.findRenderObject() as RenderBox?;
      final origin = box != null ? box.localToGlobal(Offset.zero) & box.size : null;

      final result = await WhatsAppShareService.shareViaNativeSheet(
        shop: shop,
        order: widget.order,
        message: _messageCtrl.text.trim(),
        preloadedPdfBytes: _cachedPdfBytes,
        template: _selectedTemplate,
        sharePositionOrigin: origin,
      );

      if (!mounted) return;

      setState(() {
        if (result.status == WhatsAppShareStatus.success) {
          _statusBannerText = 'Share sheet opened! Choose WhatsApp to send bill to ${widget.order.customerName}.';
          _statusBannerColor = AppColors.success;
        } else if (result.status == WhatsAppShareStatus.dismissed) {
          _statusBannerText = 'Share closed. You can retry anytime or open WhatsApp directly.';
          _statusBannerColor = AppColors.warning;
        } else {
          _statusBannerText = result.message;
          _statusBannerColor = AppColors.error;
        }
      });

      if (result.didOpenShare) {
        widget.onShareCompleted?.call();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _statusBannerText = 'Sharing error: ${e.toString()}';
          _statusBannerColor = AppColors.error;
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isSharing = false);
      }
    }
  }

  Future<void> _handleOpenDirectChat() async {
    if (_isOpeningChat || _isSharing) return;

    final phone = _phoneCtrl.text.trim();
    if (phone.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter customer WhatsApp phone number first.'),
          backgroundColor: AppColors.warning,
        ),
      );
      return;
    }

    final cleaned = WhatsAppShareService.cleanPhoneNumber(phone);
    if (!WhatsAppShareService.isValidPhoneNumber(cleaned)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Invalid phone number format. Please check 10-digit number and country code.'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    setState(() => _isOpeningChat = true);

    try {
      final opened = await WhatsAppShareService.openWhatsAppDirectChat(
        phone: cleaned,
        message: _messageCtrl.text.trim(),
      );

      if (!mounted) return;

      if (opened) {
        setState(() {
          _statusBannerText = 'WhatsApp chat opened! You can review the message and tap Send.';
          _statusBannerColor = _whatsAppGreen;
        });
        widget.onShareCompleted?.call();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not open WhatsApp directly. Try "Share via WhatsApp" instead.'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error launching WhatsApp: ${e.toString()}'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isOpeningChat = false);
      }
    }
  }

  void _copyMessageToClipboard() {
    Clipboard.setData(ClipboardData(text: _messageCtrl.text));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Message copied to clipboard!'),
        backgroundColor: AppColors.success,
        duration: Duration(seconds: 2),
      ),
    );
  }

  void _openPdfPreview() {
    showDialog(
      context: context,
      builder: (ctx) => PdfInvoiceModal(
        order: widget.order,
        initialTemplate: _selectedTemplate,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final isMobile = screenWidth < 650;
    final o = widget.order;
    final pdfFilename = WhatsAppShareService.buildPdfFilename(
      o.invoiceNumber,
      template: _selectedTemplate,
    );
    final hasValidPhone = WhatsAppShareService.isValidPhoneNumber(_phoneCtrl.text.trim());

    return Dialog(
      backgroundColor: AppTheme.cardDark,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppTheme.cardBorderDark),
      ),
      insetPadding: EdgeInsets.symmetric(
        horizontal: isMobile ? 12 : 32,
        vertical: 24,
      ),
      child: Container(
        width: 580,
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.9,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Modal Header
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: AppTheme.cardBorderDark)),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: _whatsAppGreen.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.chat_rounded, color: _whatsAppGreen, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Share Invoice via WhatsApp',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Bill: ${o.invoiceNumber} • ${o.customerName}',
                          style: const TextStyle(fontSize: 12, color: AppColors.secondaryText),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: AppColors.mutedText),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),

            // Scrollable Composer Content
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Status Banner (if active)
                    if (_statusBannerText != null) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: _statusBannerColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: _statusBannerColor.withValues(alpha: 0.4)),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.info_outline_rounded, color: _statusBannerColor, size: 18),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                _statusBannerText!,
                                style: TextStyle(
                                  color: _statusBannerColor,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],

                    // Bill Summary Card
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('CUSTOMER', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppColors.mutedText)),
                                const SizedBox(height: 2),
                                Text(
                                  o.customerName,
                                  style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.primaryText, fontSize: 13.5),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          Container(height: 28, width: 1, color: AppColors.border),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('INVOICE #', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppColors.mutedText)),
                                const SizedBox(height: 2),
                                Text(
                                  o.invoiceNumber,
                                  style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.accent, fontSize: 13.5),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          Container(height: 28, width: 1, color: AppColors.border),
                          const SizedBox(width: 14),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              const Text('TOTAL AMOUNT', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppColors.mutedText)),
                              const SizedBox(height: 2),
                              Text(
                                RegionalFormatter.formatCurrency(o.netTotal),
                                style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.success, fontSize: 14),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // WhatsApp Phone Number Field
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Flexible(
                          child: Text(
                            'WhatsApp Phone Number',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (!hasValidPhone)
                          const Flexible(
                            child: Text(
                              'Required for direct WhatsApp',
                              style: TextStyle(fontSize: 11, color: AppColors.warning, fontWeight: FontWeight.w500),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _phoneCtrl,
                      keyboardType: TextInputType.phone,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: 'e.g. 9876543210 or +91 98765 43210',
                        prefixIcon: const Icon(Icons.phone_rounded, size: 18, color: _whatsAppGreen),
                        suffixIcon: _phoneCtrl.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear_rounded, size: 16),
                                onPressed: () => setState(() => _phoneCtrl.clear()),
                              )
                            : null,
                      ),
                    ),
                    if (_phoneCtrl.text.trim().isEmpty)
                      const Padding(
                        padding: EdgeInsets.only(top: 4, left: 4),
                        child: Text(
                          'Tip: Phone number is empty. You can enter it now or select the recipient inside WhatsApp.',
                          style: TextStyle(fontSize: 11, color: AppColors.mutedText),
                        ),
                      ),
                    const SizedBox(height: 16),

                    // Editable Message Body
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Message Text (Editable)',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white),
                        ),
                        Row(
                          children: [
                            TextButton.icon(
                              onPressed: _copyMessageToClipboard,
                              icon: const Icon(Icons.copy_rounded, size: 13),
                              label: const Text('Copy', style: TextStyle(fontSize: 11)),
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                foregroundColor: AppColors.accent,
                              ),
                            ),
                            TextButton.icon(
                              onPressed: _resetToDefaultMessage,
                              icon: const Icon(Icons.restore_rounded, size: 13),
                              label: const Text('Reset', style: TextStyle(fontSize: 11)),
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                foregroundColor: AppColors.secondaryText,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _messageCtrl,
                      maxLines: 7,
                      style: const TextStyle(fontSize: 12.5, height: 1.4, color: AppColors.primaryText),
                      decoration: const InputDecoration(
                        hintText: 'Enter invoice message...',
                        contentPadding: EdgeInsets.all(12),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Existing PDF Attachment Card
                    const Text(
                      'Invoice Template & Attached PDF',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                    const SizedBox(height: 6),
                    InvoiceTemplateSelector(
                      selectedTemplate: _selectedTemplate,
                      enabled: !_isSharing,
                      onChanged: (template) {
                        setState(() {
                          _selectedTemplate = template;
                          _cachedPdfBytes = null;
                        });
                        _loadAndVerifyPdf();
                      },
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: _pdfError != null ? AppColors.error : AppColors.border,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: AppColors.error.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(Icons.picture_as_pdf_rounded, color: AppColors.error, size: 22),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  pdfFilename,
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppColors.primaryText),
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 2),
                                if (_isLoadingPdf)
                                  const Text('Preparing existing PDF...', style: TextStyle(fontSize: 11, color: AppColors.accent))
                                else if (_pdfError != null)
                                  Text(_pdfError!, style: const TextStyle(fontSize: 11, color: AppColors.error))
                                else
                                  Text(
                                    '${((_cachedPdfBytes?.length ?? 0) / 1024).toStringAsFixed(1)} KB • Verified official bill layout',
                                    style: const TextStyle(fontSize: 11, color: AppColors.success),
                                  ),
                              ],
                            ),
                          ),
                          if (_cachedPdfBytes != null)
                            OutlinedButton.icon(
                              onPressed: _openPdfPreview,
                              icon: const Icon(Icons.visibility_outlined, size: 14),
                              label: const Text('Preview', style: TextStyle(fontSize: 11)),
                              style: OutlinedButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              ),
                            )
                          else if (_pdfError != null)
                            IconButton(
                              icon: const Icon(Icons.refresh_rounded, size: 18, color: AppColors.accent),
                              onPressed: _loadAndVerifyPdf,
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Informative note regarding free native WhatsApp sharing flow and Android capabilities
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.03),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppColors.border.withValues(alpha: 0.5)),
                      ),
                      child: const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.shield_outlined, size: 15, color: AppColors.accent),
                              SizedBox(width: 8),
                              Text(
                                'Free Android WhatsApp Sharing',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white),
                              ),
                            ],
                          ),
                          SizedBox(height: 6),
                          Text(
                            '• "Share via WhatsApp": Opens Android native share with the verified invoice PDF and marketing message. Select WhatsApp and the customer\'s chat, then tap Send.\n'
                            '• "Open WhatsApp Chat": Directly opens 1-on-1 chat with prefilled marketing message (PDF cannot be auto-attached via WhatsApp deep link without native share).\n'
                            '• 100% Free & Private: No third-party API fees or duplicate records.',
                            style: TextStyle(fontSize: 11, color: AppColors.secondaryText, height: 1.35),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Modal Footer Actions
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: AppTheme.cardBorderDark)),
              ),
              child: Row(
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Close'),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        alignment: WrapAlignment.end,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (hasValidPhone)
                            OutlinedButton.icon(
                              onPressed: _isSharing || _isOpeningChat ? null : _handleOpenDirectChat,
                              icon: _isOpeningChat
                                  ? const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(strokeWidth: 2, color: _whatsAppGreen),
                                    )
                                  : const Icon(Icons.chat_bubble_outline_rounded, size: 14, color: _whatsAppGreen),
                              label: Text(
                                _isOpeningChat ? 'Opening...' : 'Open WhatsApp Chat',
                                style: const TextStyle(fontSize: 11.5, color: _whatsAppGreen),
                              ),
                              style: OutlinedButton.styleFrom(
                                side: const BorderSide(color: _whatsAppDark),
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              ),
                            ),
                          ElevatedButton.icon(
                            onPressed: _isSharing || _isOpeningChat || _isLoadingPdf ? null : _handleShareViaNative,
                            icon: _isSharing
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                  )
                                : const Icon(Icons.share_rounded, size: 15),
                            label: Text(
                              _isSharing ? 'Opening...' : 'Share via WhatsApp',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _whatsAppGreen,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
