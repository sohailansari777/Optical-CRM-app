import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/network/api_exceptions.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../data/models/user_model.dart';
import '../../providers/app_state_provider.dart';
import '../../widgets/app_card.dart';
import '../auth/presentation/auth_controller.dart';

class AiSettingsCard extends ConsumerStatefulWidget {
  const AiSettingsCard({super.key});

  @override
  ConsumerState<AiSettingsCard> createState() => _AiSettingsCardState();
}

class _AiSettingsCardState extends ConsumerState<AiSettingsCard> {
  static const List<String> _defaultModels = [
    'gemini-3.5-flash-lite',
    'gemini-3.5-flash',
    'gemini-3.0-flash',
    'gemini-2.5-flash-lite',
  ];

  final _apiKeyCtrl = TextEditingController();
  bool _obscureKey = true;
  bool _isSaving = false;
  bool _configured = false;
  String _source = 'none';
  String _maskedKey = '';
  String _selectedModel = _defaultModels.first;
  List<String> _availableModels = _defaultModels;
  String? _statusMessage;
  bool _statusIsError = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(_loadConfig);
  }

  @override
  void dispose() {
    _apiKeyCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadConfig() async {
    if (!mounted) return;
    final user = ref.read(appStateProvider).currentUser;
    if (user.id.isEmpty) return;

    try {
      final client = ref.read(apiClientProvider);
      final res = await client.get('/ai/config');
      final data = res['data'];
      if (data is Map<String, dynamic> && mounted) {
        _applyConfig(data);
      }
    } catch (_) {
      // Keep quiet in offline/unconfigured states
    }
  }

  void _applyConfig(Map<String, dynamic> data) {
    final modelsRaw = data['availableModels'];
    final models = modelsRaw is List && modelsRaw.isNotEmpty
        ? modelsRaw.map((e) => e.toString()).toList()
        : _defaultModels;
    final model = data['model']?.toString() ?? models.first;

    setState(() {
      _configured = data['configured'] == true;
      _source = data['source']?.toString() ?? 'none';
      _maskedKey = data['maskedKey']?.toString() ?? '';
      _availableModels = models;
      _selectedModel = models.contains(model) ? model : models.first;
    });
  }

  Future<void> _saveConfig() async {
    final key = _apiKeyCtrl.text.trim();
    if (key.isNotEmpty && key.length < 10) {
      setState(() {
        _statusIsError = true;
        _statusMessage = 'Please enter a valid Gemini API key.';
      });
      return;
    }

    setState(() {
      _isSaving = true;
      _statusMessage = null;
      _statusIsError = false;
    });

    try {
      final client = ref.read(apiClientProvider);
      final body = <String, dynamic>{'model': _selectedModel};
      if (key.isNotEmpty) {
        body['apiKey'] = key;
      }
      final res = await client.put('/ai/config', body: body);
      final data = res['data'];
      if (data is Map<String, dynamic> && mounted) {
        _applyConfig(data);
      }
      if (!mounted) return;
      _apiKeyCtrl.clear();
      setState(() {
        _statusIsError = false;
        _statusMessage = 'AI Assistant settings saved securely.';
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _statusIsError = true;
        _statusMessage = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _statusIsError = true;
        _statusMessage = 'Failed to save AI settings.';
      });
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Future<void> _removeCustomKey() async {
    setState(() {
      _isSaving = true;
      _statusMessage = null;
      _statusIsError = false;
    });

    try {
      final client = ref.read(apiClientProvider);
      final res = await client.delete('/ai/config');
      final data = res['data'];
      if (data is Map<String, dynamic> && mounted) {
        _applyConfig(data);
      }
      if (!mounted) return;
      setState(() {
        _statusIsError = false;
        _statusMessage = _source == 'env'
            ? 'Custom key removed. Using server .env Gemini key.'
            : 'Custom Gemini API key removed.';
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _statusIsError = true;
        _statusMessage = e.message;
      });
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(appStateProvider).currentUser;
    final isOwner = user.role == UserRole.owner;
    final isMobile = MediaQuery.of(context).size.width < 768;

    final badgeColor = !_configured
        ? AppColors.warning
        : _source == 'shop'
            ? AppColors.success
            : AppColors.info;
    final badgeLabel = !_configured
        ? 'Not Configured'
        : _source == 'shop'
            ? 'Custom Shop Key Active'
            : 'Server .env Key Active';

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              const Text(
                '5. AI ASSISTANT (GEMINI API)',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.accent),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.12),
                  borderRadius: AppSpacing.borderRadiusSm,
                  border: Border.all(color: badgeColor.withValues(alpha: 0.35)),
                ),
                child: Text(
                  _maskedKey.isNotEmpty ? '$badgeLabel • $_maskedKey' : badgeLabel,
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: badgeColor),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          const Text(
            'Optional: Save a shop-specific free-tier Gemini API key from Google AI Studio (encrypted on server). '
            'If left empty, the backend automatically uses GEMINI_API_KEY from backend/.env.',
            style: TextStyle(fontSize: 12.5, color: AppColors.secondaryText),
          ),
          const SizedBox(height: AppSpacing.md),
          if (_statusMessage != null) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                color: (_statusIsError ? AppColors.error : AppColors.success).withValues(alpha: 0.1),
                borderRadius: AppSpacing.borderRadiusSm,
                border: Border.all(
                  color: (_statusIsError ? AppColors.error : AppColors.success).withValues(alpha: 0.35),
                ),
              ),
              child: Text(
                _statusMessage!,
                style: TextStyle(
                  fontSize: 12,
                  color: _statusIsError ? AppColors.error : AppColors.success,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          if (isMobile) ...[
            _buildApiKeyField(isOwner),
            const SizedBox(height: AppSpacing.md),
            _buildModelDropdown(isOwner),
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: _buildApiKeyField(isOwner)),
                const SizedBox(width: AppSpacing.md),
                Expanded(flex: 2, child: _buildModelDropdown(isOwner)),
              ],
            ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              ElevatedButton.icon(
                onPressed: (!isOwner || _isSaving) ? null : _saveConfig,
                icon: _isSaving
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.save_outlined, size: 16),
                label: const Text('Save AI Settings'),
              ),
              if (isOwner && _source == 'shop')
                OutlinedButton.icon(
                  onPressed: _isSaving ? null : _removeCustomKey,
                  icon: const Icon(Icons.delete_outline_rounded, size: 16, color: AppColors.error),
                  label: const Text('Remove Custom Key', style: TextStyle(color: AppColors.error)),
                  style: OutlinedButton.styleFrom(side: const BorderSide(color: AppColors.error)),
                ),
            ],
          ),
          if (!isOwner) ...[
            const SizedBox(height: AppSpacing.xs),
            const Text(
              'Only the Shop Owner can add, update, or remove the Gemini API key.',
              style: TextStyle(fontSize: 11, color: AppColors.warning, fontStyle: FontStyle.italic),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildApiKeyField(bool isOwner) {
    return TextFormField(
      controller: _apiKeyCtrl,
      enabled: isOwner && !_isSaving,
      obscureText: _obscureKey,
      decoration: InputDecoration(
        labelText: 'Gemini API Key (Leave blank to keep existing)',
        hintText: 'AIza...',
        prefixIcon: const Icon(Icons.key_rounded, size: 18),
        suffixIcon: IconButton(
          icon: Icon(
            _obscureKey ? Icons.visibility_off_outlined : Icons.visibility_outlined,
            size: 18,
          ),
          onPressed: () => setState(() => _obscureKey = !_obscureKey),
        ),
      ),
    );
  }

  Widget _buildModelDropdown(bool isOwner) {
    return DropdownButtonFormField<String>(
      initialValue: _selectedModel,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'Model (Free / Low-Token)',
        prefixIcon: Icon(Icons.tune_rounded, size: 18),
      ),
      items: _availableModels
          .map(
            (m) => DropdownMenuItem(
              value: m,
              child: Text(m, overflow: TextOverflow.ellipsis),
            ),
          )
          .toList(),
      onChanged: (!isOwner || _isSaving)
          ? null
          : (val) {
              if (val != null) setState(() => _selectedModel = val);
            },
    );
  }
}
