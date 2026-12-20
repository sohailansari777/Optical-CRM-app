import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/network/api_exceptions.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../data/models/user_model.dart';
import '../../providers/app_state_provider.dart';
import '../../widgets/app_card.dart';
import '../auth/presentation/auth_controller.dart';

class _ChatMessage {
  final String role; // 'user' | 'assistant'
  final String content;
  final int totalTokens;
  final List<String> contextTags;
  final bool isError;

  const _ChatMessage({
    required this.role,
    required this.content,
    this.totalTokens = 0,
    this.contextTags = const [],
    this.isError = false,
  });
}

class AiAssistantScreen extends ConsumerStatefulWidget {
  final ValueChanged<String>? onNavigate;

  const AiAssistantScreen({super.key, this.onNavigate});

  @override
  ConsumerState<AiAssistantScreen> createState() => _AiAssistantScreenState();
}

class _AiAssistantScreenState extends ConsumerState<AiAssistantScreen> {
  final _inputCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final List<_ChatMessage> _messages = [];

  bool _configChecked = false;
  bool _configured = false;
  String _source = 'none';
  String _model = 'gemini-3.5-flash-lite';
  bool _isSending = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(_loadConfig);
  }

  @override
  void dispose() {
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadConfig() async {
    if (!mounted) return;
    final user = ref.read(appStateProvider).currentUser;
    if (user.id.isEmpty) {
      setState(() => _configChecked = true);
      return;
    }

    try {
      final client = ref.read(apiClientProvider);
      final res = await client.get('/ai/config');
      final data = res['data'];
      if (data is Map<String, dynamic> && mounted) {
        setState(() {
          _configured = data['configured'] == true;
          _source = data['source']?.toString() ?? 'none';
          _model = data['model']?.toString() ?? 'gemini-3.5-flash-lite';
          _configChecked = true;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _configChecked = true);
      }
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendMessage([String? presetText]) async {
    final text = (presetText ?? _inputCtrl.text).trim();
    if (text.isEmpty || _isSending) return;

    if (presetText == null) {
      _inputCtrl.clear();
    }

    final historyPayload = _messages
        .where((m) => !m.isError)
        .toList()
        .reversed
        .take(4)
        .toList()
        .reversed
        .map((m) => {'role': m.role, 'content': m.content})
        .toList();

    setState(() {
      _messages.add(_ChatMessage(role: 'user', content: text));
      _isSending = true;
    });
    _scrollToBottom();

    try {
      final client = ref.read(apiClientProvider);
      final res = await client.post('/ai/chat', body: {
        'message': text,
        'history': historyPayload,
      });
      final data = res['data'];
      if (!mounted) return;
      if (data is Map<String, dynamic>) {
        final usage = data['usage'];
        final totalTokens = usage is Map ? (int.tryParse('${usage['totalTokens']}') ?? 0) : 0;
        final tagsRaw = data['contextTags'];
        final tags = tagsRaw is List ? tagsRaw.map((e) => e.toString()).toList() : const <String>[];
        setState(() {
          _configured = true;
          _model = data['model']?.toString() ?? _model;
          _source = data['source']?.toString() ?? _source;
          _messages.add(
            _ChatMessage(
              role: 'assistant',
              content: data['reply']?.toString() ?? '',
              totalTokens: totalTokens,
              contextTags: tags,
            ),
          );
          _isSending = false;
        });
      } else {
        setState(() => _isSending = false);
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        if (e.code == 'AI_NOT_CONFIGURED') {
          _configured = false;
        }
        _messages.add(
          _ChatMessage(
            role: 'assistant',
            content: e.message,
            isError: true,
          ),
        );
        _isSending = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _messages.add(
          const _ChatMessage(
            role: 'assistant',
            content: 'Unable to reach AI Assistant right now. Please try again.',
            isError: true,
          ),
        );
        _isSending = false;
      });
    }
    _scrollToBottom();
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(appStateProvider).currentUser;
    final canViewFinancials = user.role == UserRole.owner || user.role == UserRole.manager;
    final isOwner = user.role == UserRole.owner;
    final isMobile = MediaQuery.of(context).size.width < 768;

    final prompts = canViewFinancials
        ? const [
            'Aaj ki total sales aur collection kitni hai?',
            'Pending dues kis customer par zyada hai?',
            'Kaunse frames low stock mein hain?',
            'Cancelled orders aur refund ka summary do',
            'Blue-cut vs photochromic lens difference?',
          ]
        : const [
            'Kaunse frames low stock mein hain?',
            'Lens boxes ka summary dikhao',
            'Customer ko progressive lens kaise explain karein?',
          ];

    final statusLabel = !_configChecked
        ? 'Checking...'
        : _configured
            ? '$_model • ${_source == 'shop' ? 'Shop Key' : 'Server .env'}'
            : 'Not Configured';

    final statusColor = !_configChecked
        ? AppColors.secondaryText
        : _configured
            ? AppColors.success
            : AppColors.warning;

    return Padding(
      padding: EdgeInsets.all(isMobile ? AppSpacing.md : AppSpacing.xxl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.sm,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'AI Assistant',
                    style: TextStyle(
                      fontSize: isMobile ? 20 : 24,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primaryText,
                    ),
                  ),
                  const SizedBox(height: 2),
                  const Text(
                    'Ask about your live shop data or any general optical question (low-token mode).',
                    style: TextStyle(color: AppColors.secondaryText, fontSize: 12.5),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.1),
                      borderRadius: AppSpacing.borderRadiusSm,
                      border: Border.all(color: statusColor.withValues(alpha: 0.3)),
                    ),
                    child: Text(
                      statusLabel,
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: statusColor),
                    ),
                  ),
                  if (_messages.isNotEmpty) ...[
                    const SizedBox(width: AppSpacing.xs),
                    IconButton(
                      onPressed: _isSending ? null : () => setState(_messages.clear),
                      tooltip: 'Clear chat',
                      icon: const Icon(Icons.delete_sweep_outlined, color: AppColors.secondaryText),
                    ),
                  ],
                  if (isOwner && widget.onNavigate != null) ...[
                    const SizedBox(width: AppSpacing.xs),
                    OutlinedButton.icon(
                      onPressed: () => widget.onNavigate!('settings'),
                      icon: const Icon(Icons.key_rounded, size: 15),
                      label: const Text('API Key', style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ],
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),

          if (_configChecked && !_configured) ...[
            AppCard(
              backgroundColor: AppColors.warning.withValues(alpha: 0.07),
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpacing.md,
                runSpacing: AppSpacing.sm,
                children: [
                  const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.info_outline_rounded, color: AppColors.warning, size: 18),
                      SizedBox(width: AppSpacing.sm),
                      Flexible(
                        child: Text(
                          'Gemini API key is not configured yet. Add a free key in Shop Settings -> AI Assistant or set GEMINI_API_KEY in backend/.env.',
                          style: TextStyle(fontSize: 12.5, color: AppColors.primaryText),
                        ),
                      ),
                    ],
                  ),
                  if (isOwner && widget.onNavigate != null)
                    ElevatedButton(
                      onPressed: () => widget.onNavigate!('settings'),
                      child: const Text('Open Settings'),
                    ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
          ],

          // Quick Prompts
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: prompts
                  .map(
                    (prompt) => Padding(
                      padding: const EdgeInsets.only(right: AppSpacing.sm),
                      child: ActionChip(
                        label: Text(prompt, style: const TextStyle(fontSize: 12)),
                        backgroundColor: AppColors.surfaceElevated,
                        side: const BorderSide(color: AppColors.border),
                        onPressed: _isSending ? null : () => _sendMessage(prompt),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          // Chat Area
          Expanded(
            child: AppCard(
              padding: EdgeInsets.all(isMobile ? AppSpacing.sm : AppSpacing.lg),
              child: Column(
                children: [
                  Expanded(
                    child: _messages.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: const [
                                Icon(Icons.chat_bubble_outline_rounded, size: 36, color: AppColors.mutedText),
                                SizedBox(height: AppSpacing.sm),
                                Text(
                                  'Start a conversation using a quick prompt above or type your question.',
                                  style: TextStyle(color: AppColors.secondaryText, fontSize: 13),
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ),
                          )
                        : ListView.builder(
                            controller: _scrollCtrl,
                            itemCount: _messages.length + (_isSending ? 1 : 0),
                            itemBuilder: (context, index) {
                              if (index == _messages.length && _isSending) {
                                return const Padding(
                                  padding: EdgeInsets.symmetric(vertical: AppSpacing.sm),
                                  child: Align(
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      'Thinking...',
                                      style: TextStyle(fontSize: 12, color: AppColors.secondaryText),
                                    ),
                                  ),
                                );
                              }
                              final msg = _messages[index];
                              final isUser = msg.role == 'user';
                              return Align(
                                alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
                                child: Container(
                                  constraints: const BoxConstraints(maxWidth: 680),
                                  margin: const EdgeInsets.only(bottom: AppSpacing.md),
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                  decoration: BoxDecoration(
                                    color: isUser
                                        ? AppColors.accent
                                        : msg.isError
                                            ? AppColors.error.withValues(alpha: 0.1)
                                            : AppColors.surfaceInput,
                                    borderRadius: AppSpacing.borderRadiusMd,
                                    border: isUser
                                        ? null
                                        : Border.all(
                                            color: msg.isError ? AppColors.error.withValues(alpha: 0.4) : AppColors.border,
                                          ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      SelectableText(
                                        msg.content,
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          height: 1.4,
                                          color: isUser
                                              ? Colors.white
                                              : msg.isError
                                                  ? AppColors.error
                                                  : AppColors.primaryText,
                                        ),
                                      ),
                                      if (!isUser && !msg.isError && msg.totalTokens > 0) ...[
                                        const SizedBox(height: 6),
                                        Text(
                                          '${msg.totalTokens} tokens${msg.contextTags.isNotEmpty ? ' • ${msg.contextTags.join(', ')}' : ''}',
                                          style: const TextStyle(fontSize: 10.5, color: AppColors.mutedText),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                  const Divider(color: AppColors.border, height: AppSpacing.lg),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _inputCtrl,
                          enabled: !_isSending,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _sendMessage(),
                          decoration: const InputDecoration(
                            hintText: 'Ask about sales, dues, stock, customer power, or anything...',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      ElevatedButton.icon(
                        onPressed: _isSending ? null : () => _sendMessage(),
                        icon: const Icon(Icons.send_rounded, size: 16),
                        label: const Text('Send'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
