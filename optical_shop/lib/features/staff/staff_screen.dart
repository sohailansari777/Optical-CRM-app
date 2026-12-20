import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/network/api_exceptions.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../data/models/user_model.dart';
import '../../providers/app_state_provider.dart';
import '../../widgets/app_card.dart';
import '../auth/presentation/auth_controller.dart';
import '../authentication/validators/auth_validators.dart';

class TeamMember {
  final String id;
  final String name;
  final String email;
  final String mobile;
  final UserRole role;
  final bool isActive;
  final bool emailVerified;

  const TeamMember({
    required this.id,
    required this.name,
    required this.email,
    this.mobile = '',
    required this.role,
    this.isActive = true,
    this.emailVerified = false,
  });

  factory TeamMember.fromJson(Map<String, dynamic> json) {
    final roleStr = (json['role']?.toString() ?? 'staff').toLowerCase();
    final role = roleStr == 'owner'
        ? UserRole.owner
        : roleStr == 'manager'
            ? UserRole.manager
            : UserRole.staff;

    return TeamMember(
      id: (json['id'] ?? json['_id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      mobile: (json['mobile'] ?? json['phone'] ?? '').toString(),
      role: role,
      isActive: json['isActive'] != false,
      emailVerified: json['emailVerified'] == true,
    );
  }

  TeamMember copyWith({bool? isActive, bool? emailVerified}) {
    return TeamMember(
      id: id,
      name: name,
      email: email,
      mobile: mobile,
      role: role,
      isActive: isActive ?? this.isActive,
      emailVerified: emailVerified ?? this.emailVerified,
    );
  }

  String get roleDisplayName {
    switch (role) {
      case UserRole.owner:
        return 'Owner';
      case UserRole.manager:
        return 'Manager';
      case UserRole.staff:
        return 'Staff';
    }
  }
}

class StaffScreen extends ConsumerStatefulWidget {
  const StaffScreen({super.key});

  @override
  ConsumerState<StaffScreen> createState() => _StaffScreenState();
}

class _StaffScreenState extends ConsumerState<StaffScreen> {
  List<TeamMember> _members = const [];
  bool _isLoading = false;
  String? _loadError;
  final Set<String> _updatingMemberIds = {};

  @override
  void initState() {
    super.initState();
    Future.microtask(_loadTeamMembers);
  }

  Future<void> _loadTeamMembers() async {
    if (!mounted) return;
    final currentUser = ref.read(appStateProvider).currentUser;
    if (currentUser.id.isEmpty ||
        (currentUser.role != UserRole.owner && currentUser.role != UserRole.manager)) {
      return;
    }

    setState(() {
      _isLoading = true;
      _loadError = null;
    });

    try {
      final client = ref.read(apiClientProvider);
      final res = await client.get('/users');
      final rawList = res['data'];
      if (rawList is List) {
        final parsed = rawList
            .whereType<Map<String, dynamic>>()
            .map(TeamMember.fromJson)
            .toList();
        if (!mounted) return;
        setState(() {
          _members = parsed;
          _isLoading = false;
        });
        return;
      }
      if (!mounted) return;
      setState(() => _isLoading = false);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError = 'Unable to load team members right now.';
      });
    }
  }

  String? _validateStrongPassword(String? value) {
    final text = value ?? '';
    if (text.length < 8) {
      return 'Minimum 8 characters required.';
    }
    if (!RegExp(r'[A-Z]').hasMatch(text)) {
      return 'Include at least 1 uppercase letter.';
    }
    if (!RegExp(r'[a-z]').hasMatch(text)) {
      return 'Include at least 1 lowercase letter.';
    }
    if (!RegExp(r'[0-9]').hasMatch(text)) {
      return 'Include at least 1 number.';
    }
    return null;
  }

  Future<void> _openAddMemberDialog() async {
    final createdMember = await showDialog<TeamMember>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _AddStaffMemberDialog(
        validatePassword: _validateStrongPassword,
        onSendEmailOtp: ({required String email, required String name}) async {
          final client = ref.read(apiClientProvider);
          final res = await client.post('/users/send-email-otp', body: {
            'email': email,
            'name': name,
          });
          final data = res['data'];
          return data is Map<String, dynamic> ? data : const <String, dynamic>{};
        },
        onVerifyEmailOtp: ({required String email, required String otp}) async {
          final client = ref.read(apiClientProvider);
          final res = await client.post('/users/verify-email-otp', body: {
            'email': email,
            'otp': otp,
          });
          final data = res['data'];
          if (data is Map<String, dynamic>) {
            return data['verificationToken']?.toString() ?? '';
          }
          return '';
        },
        onCreateAccount: ({
          required String name,
          required String email,
          required String mobile,
          required String role,
          required String password,
          required String emailVerificationToken,
        }) async {
          final client = ref.read(apiClientProvider);
          final res = await client.post('/users', body: {
            'name': name,
            'email': email,
            'mobile': mobile,
            'role': role,
            'password': password,
            'emailVerificationToken': emailVerificationToken,
          });
          final data = res['data'];
          if (data is Map<String, dynamic>) {
            return TeamMember.fromJson(data);
          }
          return null;
        },
      ),
    );

    if (createdMember != null && mounted) {
      setState(() {
        _members = [createdMember, ..._members.where((m) => m.id != createdMember.id)];
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${createdMember.roleDisplayName} "${createdMember.name}" created (${createdMember.email}). They can now sign in with Email & Password.',
          ),
        ),
      );
    }
  }

  Future<void> _toggleMemberStatus(TeamMember member) async {
    final nextActive = !member.isActive;
    setState(() => _updatingMemberIds.add(member.id));

    try {
      final client = ref.read(apiClientProvider);
      await client.patch('/users/${member.id}/status', body: {'isActive': nextActive});
      if (!mounted) return;
      setState(() {
        _members = _members
            .map((m) => m.id == member.id ? m.copyWith(isActive: nextActive) : m)
            .toList();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${member.name} has been ${nextActive ? "activated" : "deactivated"}.',
          ),
        ),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: AppColors.error, content: Text(e.message)),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(backgroundColor: AppColors.error, content: Text('Failed to update member status.')),
      );
    } finally {
      if (mounted) {
        setState(() => _updatingMemberIds.remove(member.id));
      }
    }
  }

  List<TeamMember> _effectiveMembers(UserModel currentUser) {
    if (_members.isNotEmpty) return _members;
    if (currentUser.id.isNotEmpty || currentUser.name.isNotEmpty || currentUser.email.isNotEmpty) {
      return [
        TeamMember(
          id: currentUser.id,
          name: currentUser.name,
          email: currentUser.email,
          mobile: currentUser.phone,
          role: currentUser.role,
        ),
      ];
    }
    return const [];
  }

  @override
  Widget build(BuildContext context) {
    final appState = ref.watch(appStateProvider);
    final currentUser = appState.currentUser;
    final canAddTeam = currentUser.role == UserRole.owner || currentUser.role == UserRole.manager;
    final isOwner = currentUser.role == UserRole.owner;
    final screenWidth = MediaQuery.of(context).size.width;
    final isMobile = screenWidth < 768;

    final displayMembers = _effectiveMembers(currentUser);

    return Padding(
      padding: EdgeInsets.all(isMobile ? AppSpacing.lg : AppSpacing.xxl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.md,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Staff & Manager Access',
                      style: TextStyle(fontSize: isMobile ? 20 : 24, fontWeight: FontWeight.bold, color: AppColors.primaryText),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Owner signs in with Google; Staff and Managers sign in with Email & Password.',
                      style: TextStyle(color: AppColors.secondaryText, fontSize: isMobile ? 12 : 13),
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      onPressed: _isLoading ? null : _loadTeamMembers,
                      tooltip: 'Refresh Team',
                      icon: const Icon(Icons.refresh_rounded, color: AppColors.secondaryText),
                    ),
                    if (canAddTeam) ...[
                      const SizedBox(width: AppSpacing.xs),
                      ElevatedButton.icon(
                        onPressed: _openAddMemberDialog,
                        icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                        label: const Text('Add Staff / Manager'),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          // Compact Role Permissions Reference
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: const [
              _RoleScopeChip(
                label: 'Owner',
                detail: 'Google Login • Full Shop & Financial Control',
                color: AppColors.accent,
              ),
              _RoleScopeChip(
                label: 'Manager',
                detail: 'Email Login • Operations, Dashboard & Reports',
                color: AppColors.info,
              ),
              _RoleScopeChip(
                label: 'Staff',
                detail: 'Email Login • Customers, POS, Frames, Lenses & Invoices',
                color: AppColors.success,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),

          if (_loadError != null && _members.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: AppCard(
                backgroundColor: AppColors.surface,
                child: Row(
                  children: [
                    const Icon(Icons.info_outline_rounded, color: AppColors.warning, size: 18),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        _loadError!,
                        style: const TextStyle(fontSize: 12.5, color: AppColors.secondaryText),
                      ),
                    ),
                    TextButton(
                      onPressed: _loadTeamMembers,
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            ),

          Expanded(
            child: AppCard(
              padding: EdgeInsets.all(isMobile ? AppSpacing.md : AppSpacing.lg),
              child: _isLoading && displayMembers.isEmpty
                  ? const Center(child: CircularProgressIndicator())
                  : displayMembers.isEmpty
                      ? const Center(
                          child: Text(
                            'No staff or managers added yet. Click "Add Staff / Manager" to create one.',
                            style: TextStyle(color: AppColors.secondaryText, fontSize: 13),
                          ),
                        )
                      : ListView.separated(
                          itemCount: displayMembers.length,
                          separatorBuilder: (context, index) => const Divider(color: AppColors.border),
                          itemBuilder: (context, index) {
                            final m = displayMembers[index];
                            final isCurrent = m.id == currentUser.id ||
                                (m.email.isNotEmpty && m.email.toLowerCase() == currentUser.email.toLowerCase());
                            final isUpdating = _updatingMemberIds.contains(m.id);

                            final roleIcon = m.role == UserRole.owner
                                ? Icons.admin_panel_settings
                                : m.role == UserRole.manager
                                    ? Icons.manage_accounts
                                    : Icons.badge;

                            return ListTile(
                              contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
                              leading: CircleAvatar(
                                backgroundColor: AppColors.surface,
                                child: Icon(
                                  roleIcon,
                                  color: m.isActive ? AppColors.accent : AppColors.mutedText,
                                  size: 20,
                                ),
                              ),
                              title: Wrap(
                                spacing: AppSpacing.sm,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    m.name.isEmpty ? m.email : m.name,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      color: m.isActive ? AppColors.primaryText : AppColors.mutedText,
                                    ),
                                  ),
                                  if (isCurrent)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: AppColors.accent.withValues(alpha: 0.15),
                                        borderRadius: AppSpacing.borderRadiusSm,
                                      ),
                                      child: const Text(
                                        'ACTIVE USER',
                                        style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: AppColors.accent),
                                      ),
                                    ),
                                  if (!m.isActive)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: AppColors.error.withValues(alpha: 0.12),
                                        borderRadius: AppSpacing.borderRadiusSm,
                                      ),
                                      child: const Text(
                                        'DISABLED',
                                        style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: AppColors.error),
                                      ),
                                    ),
                                  if (m.emailVerified)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: AppColors.success.withValues(alpha: 0.12),
                                        borderRadius: AppSpacing.borderRadiusSm,
                                      ),
                                      child: const Text(
                                        'VERIFIED',
                                        style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: AppColors.success),
                                      ),
                                    ),
                                ],
                              ),
                              subtitle: Text(
                                m.mobile.isNotEmpty ? '${m.email} • ${m.mobile}' : m.email,
                                style: const TextStyle(color: AppColors.secondaryText, fontSize: 12),
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
                                    decoration: BoxDecoration(
                                      color: AppColors.surfaceInput,
                                      borderRadius: AppSpacing.borderRadiusSm,
                                      border: Border.all(color: AppColors.border),
                                    ),
                                    child: Text(
                                      m.roleDisplayName,
                                      style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.primaryText, fontSize: 12),
                                    ),
                                  ),
                                  if (isOwner && !isCurrent && m.id.isNotEmpty) ...[
                                    const SizedBox(width: AppSpacing.sm),
                                    Switch(
                                      value: m.isActive,
                                      onChanged: isUpdating ? null : (_) => _toggleMemberStatus(m),
                                    ),
                                  ],
                                ],
                              ),
                            );
                          },
                        ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RoleScopeChip extends StatelessWidget {
  final String label;
  final String detail;
  final Color color;

  const _RoleScopeChip({
    required this.label,
    required this.detail,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: AppSpacing.borderRadiusSm,
        border: Border.all(color: color.withValues(alpha: 0.28)),
      ),
      child: RichText(
        text: TextSpan(
          children: [
            TextSpan(
              text: '$label: ',
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: color),
            ),
            TextSpan(
              text: detail,
              style: const TextStyle(fontSize: 11.5, color: AppColors.secondaryText),
            ),
          ],
        ),
      ),
    );
  }
}

class _AddStaffMemberDialog extends StatefulWidget {
  final String? Function(String?) validatePassword;
  final Future<Map<String, dynamic>> Function({
    required String email,
    required String name,
  }) onSendEmailOtp;
  final Future<String> Function({
    required String email,
    required String otp,
  }) onVerifyEmailOtp;
  final Future<TeamMember?> Function({
    required String name,
    required String email,
    required String mobile,
    required String role,
    required String password,
    required String emailVerificationToken,
  }) onCreateAccount;

  const _AddStaffMemberDialog({
    required this.validatePassword,
    required this.onSendEmailOtp,
    required this.onVerifyEmailOtp,
    required this.onCreateAccount,
  });

  @override
  State<_AddStaffMemberDialog> createState() => _AddStaffMemberDialogState();
}

class _AddStaffMemberDialogState extends State<_AddStaffMemberDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();
  final _mobileCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  String _selectedRole = 'staff';
  bool _obscurePassword = true;
  bool _isSendingOtp = false;
  bool _isVerifyingOtp = false;
  bool _isSubmitting = false;
  bool _otpSent = false;
  String? _otpTargetEmail;
  String? _verifiedEmail;
  String? _verificationToken;
  String? _otpStatusMessage;
  bool _otpStatusIsWarning = false;
  String? _submitError;

  bool get _isEmailVerified {
    final current = _emailCtrl.text.trim().toLowerCase();
    return _verificationToken != null &&
        _verificationToken!.isNotEmpty &&
        _verifiedEmail == current;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _otpCtrl.dispose();
    _mobileCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  void _onEmailChanged(String value) {
    final normalized = value.trim().toLowerCase();
    if (normalized != _otpTargetEmail || normalized != _verifiedEmail) {
      if (_otpSent || _verificationToken != null || _otpStatusMessage != null) {
        setState(() {
          _otpSent = false;
          _otpTargetEmail = null;
          _verifiedEmail = null;
          _verificationToken = null;
          _otpStatusMessage = null;
          _otpStatusIsWarning = false;
          _otpCtrl.clear();
        });
      }
    }
  }

  Future<void> _sendOtp() async {
    final emailError = AuthValidators.validateEmail(_emailCtrl.text);
    if (emailError != null) {
      setState(() => _submitError = emailError);
      return;
    }

    final email = _emailCtrl.text.trim().toLowerCase();
    setState(() {
      _isSendingOtp = true;
      _submitError = null;
      _otpStatusMessage = null;
      _otpStatusIsWarning = false;
    });

    try {
      final res = await widget.onSendEmailOtp(
        email: email,
        name: _nameCtrl.text.trim(),
      );
      if (!mounted) return;
      final delivered = res['delivered'] == true;
      setState(() {
        _isSendingOtp = false;
        _otpSent = true;
        _otpTargetEmail = email;
        _verifiedEmail = null;
        _verificationToken = null;
        _otpStatusIsWarning = !delivered;
        _otpStatusMessage = delivered
            ? '6-digit verification OTP sent to $email. Ask your staff/manager for the code.'
            : 'Email domain verified, but email delivery (Resend / Gmail SMTP) is not configured in backend/.env yet (set RESEND_API_KEY or SMTP credentials; check backend console log in dev mode).';
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _isSendingOtp = false;
        _submitError = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSendingOtp = false;
        _submitError = 'Failed to send verification OTP: $e';
      });
    }
  }

  Future<void> _verifyOtp() async {
    final email = _emailCtrl.text.trim().toLowerCase();
    final otp = _otpCtrl.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(otp)) {
      setState(() => _submitError = 'Enter the 6-digit OTP received on $email.');
      return;
    }

    setState(() {
      _isVerifyingOtp = true;
      _submitError = null;
    });

    try {
      final token = await widget.onVerifyEmailOtp(email: email, otp: otp);
      if (!mounted) return;
      if (token.isEmpty) {
        setState(() {
          _isVerifyingOtp = false;
          _submitError = 'Could not obtain verification token. Please try again.';
        });
        return;
      }
      setState(() {
        _isVerifyingOtp = false;
        _verifiedEmail = email;
        _verificationToken = token;
        _otpStatusIsWarning = false;
        _otpStatusMessage = 'Email verified ($email). Now set password and create account.';
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _isVerifyingOtp = false;
        _submitError = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isVerifyingOtp = false;
        _submitError = 'OTP verification failed: $e';
      });
    }
  }

  Future<void> _submit() async {
    if (!_isEmailVerified) {
      setState(() => _submitError = 'Verify the staff/manager email via 6-digit OTP first.');
      return;
    }
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _isSubmitting = true;
      _submitError = null;
    });
    try {
      final created = await widget.onCreateAccount(
        name: _nameCtrl.text.trim(),
        email: _emailCtrl.text.trim().toLowerCase(),
        mobile: _mobileCtrl.text.trim(),
        role: _selectedRole,
        password: _passwordCtrl.text,
        emailVerificationToken: _verificationToken!,
      );
      if (mounted) {
        Navigator.pop(context, created);
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _submitError = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _submitError = 'Failed to create account: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = _isSubmitting || _isSendingOtp || _isVerifyingOtp;

    return AlertDialog(
      backgroundColor: AppColors.surfaceElevated,
      shape: RoundedRectangleBorder(borderRadius: AppSpacing.borderRadiusMd),
      title: const Text(
        'Add Staff / Manager',
        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: AppColors.primaryText),
      ),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Verify the team member’s email with a 6-digit OTP before creating their login credentials.',
                  style: TextStyle(fontSize: 12.5, color: AppColors.secondaryText),
                ),
                const SizedBox(height: AppSpacing.md),
                if (_submitError != null) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    decoration: BoxDecoration(
                      color: AppColors.error.withValues(alpha: 0.1),
                      borderRadius: AppSpacing.borderRadiusSm,
                      border: Border.all(color: AppColors.error.withValues(alpha: 0.4)),
                    ),
                    child: Text(
                      _submitError!,
                      style: const TextStyle(color: AppColors.error, fontSize: 12),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                TextFormField(
                  controller: _nameCtrl,
                  enabled: !_isSubmitting,
                  decoration: const InputDecoration(
                    labelText: 'Full Name *',
                    hintText: 'e.g. Rajesh Verma',
                    prefixIcon: Icon(Icons.person_outline_rounded, size: 18),
                  ),
                  validator: AuthValidators.validateFullName,
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _emailCtrl,
                        enabled: !_isSubmitting,
                        keyboardType: TextInputType.emailAddress,
                        onChanged: _onEmailChanged,
                        decoration: InputDecoration(
                          labelText: 'Login Email *',
                          hintText: 'staff@yourshop.com',
                          prefixIcon: const Icon(Icons.email_outlined, size: 18),
                          suffixIcon: _isEmailVerified
                              ? const Icon(Icons.verified_rounded, color: AppColors.success, size: 20)
                              : null,
                        ),
                        validator: AuthValidators.validateEmail,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: OutlinedButton(
                        onPressed: busy ? null : _sendOtp,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(98, 46),
                        ),
                        child: _isSendingOtp
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : Text(_otpSent ? 'Resend OTP' : 'Send OTP'),
                      ),
                    ),
                  ],
                ),
                if (_otpStatusMessage != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    decoration: BoxDecoration(
                      color: (_isEmailVerified
                              ? AppColors.success
                              : _otpStatusIsWarning
                                  ? AppColors.warning
                                  : AppColors.info)
                          .withValues(alpha: 0.1),
                      borderRadius: AppSpacing.borderRadiusSm,
                      border: Border.all(
                        color: (_isEmailVerified
                                ? AppColors.success
                                : _otpStatusIsWarning
                                    ? AppColors.warning
                                    : AppColors.info)
                            .withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          _isEmailVerified
                              ? Icons.check_circle_outline_rounded
                              : Icons.mark_email_read_outlined,
                          size: 16,
                          color: _isEmailVerified
                              ? AppColors.success
                              : _otpStatusIsWarning
                                  ? AppColors.warning
                                  : AppColors.info,
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Expanded(
                          child: Text(
                            _otpStatusMessage!,
                            style: const TextStyle(fontSize: 12, color: AppColors.primaryText),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (_otpSent && !_isEmailVerified) ...[
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _otpCtrl,
                          enabled: !busy,
                          keyboardType: TextInputType.number,
                          maxLength: 6,
                          decoration: const InputDecoration(
                            labelText: '6-Digit Email OTP *',
                            hintText: 'Enter code from inbox',
                            prefixIcon: Icon(Icons.pin_outlined, size: 18),
                            counterText: '',
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: ElevatedButton(
                          onPressed: busy ? null : _verifyOtp,
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size(104, 46),
                          ),
                          child: _isVerifyingOtp
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                )
                              : const Text('Verify OTP'),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: AppSpacing.md),
                TextFormField(
                  controller: _mobileCtrl,
                  enabled: !_isSubmitting,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Mobile Number (Optional)',
                    hintText: 'e.g. 9876543210',
                    prefixIcon: Icon(Icons.phone_outlined, size: 18),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                DropdownButtonFormField<String>(
                  initialValue: _selectedRole,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Role & Section Access *',
                    prefixIcon: Icon(Icons.badge_outlined, size: 18),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'staff',
                      child: Text(
                        'Staff — Customers, POS, Frames, Lenses, Invoices',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    DropdownMenuItem(
                      value: 'manager',
                      child: Text(
                        'Manager — Operations, Dashboard, Stock & Reports',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                  onChanged: _isSubmitting
                      ? null
                      : (val) {
                          if (val != null) setState(() => _selectedRole = val);
                        },
                ),
                const SizedBox(height: AppSpacing.md),
                TextFormField(
                  controller: _passwordCtrl,
                  enabled: !_isSubmitting,
                  obscureText: _obscurePassword,
                  decoration: InputDecoration(
                    labelText: 'Login Password *',
                    hintText: 'Min 8 chars, A-Z, a-z, 0-9',
                    prefixIcon: const Icon(Icons.lock_outline_rounded, size: 18),
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscurePassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                        size: 18,
                      ),
                      onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                    ),
                  ),
                  validator: widget.validatePassword,
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSubmitting ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: (_isSubmitting || !_isEmailVerified) ? null : _submit,
          child: _isSubmitting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : const Text('Create Account'),
        ),
      ],
    );
  }
}
