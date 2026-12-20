import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../providers/app_state_provider.dart';
import '../../data/models/customer_model.dart';
import '../../data/models/order_model.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/regional_formatter.dart';
import '../../widgets/app_card.dart';
import 'customer_details_screen.dart';
import '../auth/presentation/auth_controller.dart';

const _uuid = Uuid();

class CustomersScreen extends ConsumerStatefulWidget {
  const CustomersScreen({super.key});

  @override
  ConsumerState<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends ConsumerState<CustomersScreen> {
  static final RegExp _nonDigitRegex = RegExp(r'\D');

  String _selectedSegment = 'All Active';
  String _selectedOrderStatus = 'All Statuses';
  String _selectedDateRange = 'All Time';
  String _searchFilter = '';

  void _openAddCustomerModal() {
    showDialog(
      context: context,
      builder: (context) => const AddCustomerDialog(),
    );
  }

  void _openCustomerDetails(CustomerModel c) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => CustomerDetailsScreen(customer: c),
      ),
    );
  }

  Future<void> _confirmArchiveCustomer(CustomerModel c) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceElevated,
        title: const Text('Archive Customer?', style: TextStyle(color: AppColors.primaryText)),
        content: Text(
          'Archive "${c.name}"?\n\n'
          'The customer will be hidden from the default active list.\n'
          'All past bills, payments, refunds, and optical prescriptions remain permanently linked and preserved.',
          style: const TextStyle(color: AppColors.secondaryText),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.warning),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Archive Customer'),
          ),
        ],
      ),
    );

    if (confirm == true && mounted) {
      final success = await ref.read(appStateProvider.notifier).archiveCustomer(c.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(success ? 'Customer "${c.name}" archived.' : 'Failed to archive customer.'),
            backgroundColor: success ? AppColors.accentDark : AppColors.error,
          ),
        );
      }
    }
  }

  Future<void> _confirmUnarchiveCustomer(CustomerModel c) async {
    final success = await ref.read(appStateProvider.notifier).unarchiveCustomer(c.id);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(success ? 'Customer "${c.name}" restored to active directory.' : 'Failed to restore customer.'),
          backgroundColor: success ? AppColors.accentDark : AppColors.error,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = ref.watch(appStateProvider);
    final now = DateTime.now();
    final q = _searchFilter.trim().toLowerCase();
    final queryDigits = q.isEmpty ? '' : q.replaceAll(_nonDigitRegex, '');
    final needsOrderStatusLookup = _selectedOrderStatus != 'All Statuses' &&
        _selectedOrderStatus != 'With Balance Due';
    final needsDateRangeLookup = _selectedDateRange != 'All Time';
    final targetOrderStatus = _selectedOrderStatus.toLowerCase().replaceAll(' ', '_');
    final sevenDaysAgo = now.subtract(const Duration(days: 7));
    final thirtyDaysAgo = now.subtract(const Duration(days: 30));

    Map<String, List<OrderModel>>? ordersByCustomerId;
    if (needsOrderStatusLookup || needsDateRangeLookup) {
      ordersByCustomerId = <String, List<OrderModel>>{};
      for (final order in appState.orders) {
        if (order.customerId.isNotEmpty) {
          (ordersByCustomerId[order.customerId] ??= <OrderModel>[]).add(order);
        }
      }
    }

    // Filter logic
    final filteredCustomers = appState.customers.where((c) {
      final matchesSearch = q.isEmpty ||
          c.name.toLowerCase().contains(q) ||
          c.id.toLowerCase().contains(q) ||
          c.phone.toLowerCase().contains(q) ||
          (queryDigits.isNotEmpty && c.phone.replaceAll(_nonDigitRegex, '').contains(queryDigits)) ||
          c.email.toLowerCase().contains(q);

      if (!matchesSearch) return false;

      // Customer Segment
      if (_selectedSegment == 'Archived') {
        if (!c.isArchived) return false;
      } else {
        if (c.isArchived) return false;
        if (_selectedSegment == 'High Value' && c.totalSpent < 10000) return false;
        if (_selectedSegment == 'Repeat' && c.totalOrdersCount <= 1) return false;
        if (_selectedSegment == 'New' && c.totalOrdersCount > 1) return false;
      }

      // Order Status Filter
      if (_selectedOrderStatus != 'All Statuses') {
        if (_selectedOrderStatus == 'With Balance Due') {
          if (c.outstandingBalance <= 0) return false;
        } else {
          final customerOrders = ordersByCustomerId![c.id];
          if (customerOrders == null || customerOrders.isEmpty) return false;
          final hasStatus = customerOrders.any((o) {
            final st = o.status.name.toLowerCase();
            if (_selectedOrderStatus == 'Pending / In Progress') {
              return st == 'inprogress' || st == 'in_progress' || st == 'pending';
            }
            return st == targetOrderStatus;
          });
          if (!hasStatus) return false;
        }
      }

      // Purchase Date Filter
      if (needsDateRangeLookup) {
        final customerOrders = ordersByCustomerId![c.id];
        if (customerOrders == null || customerOrders.isEmpty) return false;

        final hasMatchingDate = customerOrders.any((o) {
          final d = o.orderDate;
          if (_selectedDateRange == 'Today') {
            return d.year == now.year && d.month == now.month && d.day == now.day;
          } else if (_selectedDateRange == 'Last 7 Days') {
            return d.isAfter(sevenDaysAgo);
          } else if (_selectedDateRange == 'This Month') {
            return d.year == now.year && d.month == now.month;
          } else if (_selectedDateRange == 'Last 30 Days') {
            return d.isAfter(thirtyDaysAgo);
          }
          return true;
        });

        if (!hasMatchingDate) return false;
      }

      return true;
    }).toList();

    final screenWidth = MediaQuery.of(context).size.width;
    final isMobile = screenWidth < 768;

    final segmentList = ['All Active', 'New', 'Repeat', 'High Value', 'Archived'];
    final statusList = ['All Statuses', 'With Balance Due', 'Pending / In Progress', 'Ready', 'Delivered', 'Cancelled'];
    final dateRangeList = ['All Time', 'Today', 'Last 7 Days', 'This Month', 'Last 30 Days'];

    return Padding(
      padding: EdgeInsets.all(isMobile ? AppSpacing.lg : AppSpacing.xxl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Row
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.md,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Customers',
                    style: TextStyle(
                      fontSize: isMobile ? 20 : 24,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primaryText,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Customer profiles, prescriptions, and order history',
                    style: TextStyle(color: AppColors.secondaryText, fontSize: isMobile ? 12 : 13),
                  ),
                ],
              ),
              ElevatedButton.icon(
                onPressed: _openAddCustomerModal,
                icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                label: const Text('+ Add Customer'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),

          // Filters & Search Row
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Segment Chips
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: segmentList.map((segment) {
                    final isSelected = _selectedSegment == segment;
                    return Padding(
                      padding: const EdgeInsets.only(right: AppSpacing.sm),
                      child: ChoiceChip(
                        label: Text(segment),
                        selected: isSelected,
                        selectedColor: segment == 'Archived' ? AppColors.warning : AppColors.accent,
                        labelStyle: TextStyle(
                          color: isSelected ? Colors.black : AppColors.primaryText,
                          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                          fontSize: 12,
                        ),
                        backgroundColor: AppColors.surfaceElevated,
                        onSelected: (val) {
                          if (val) setState(() => _selectedSegment = segment);
                        },
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: AppSpacing.md),

              // Search + Dropdown Filters
              Wrap(
                spacing: AppSpacing.md,
                runSpacing: AppSpacing.md,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: isMobile ? double.infinity : 320,
                    child: TextField(
                      decoration: const InputDecoration(
                        hintText: 'Search by Name, Mobile, ID...',
                        prefixIcon: Icon(Icons.search_rounded, size: 18),
                        contentPadding: EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm + 2),
                      ),
                      onChanged: (val) => setState(() => _searchFilter = val),
                    ),
                  ),
                  // Order Status Dropdown
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceElevated,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _selectedOrderStatus,
                        dropdownColor: AppColors.surfaceElevated,
                        icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 18),
                        style: const TextStyle(color: AppColors.primaryText, fontSize: 13),
                        items: statusList.map((s) {
                          return DropdownMenuItem(value: s, child: Text(s));
                        }).toList(),
                        onChanged: (val) {
                          if (val != null) setState(() => _selectedOrderStatus = val);
                        },
                      ),
                    ),
                  ),
                  // Purchase Date Dropdown
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceElevated,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _selectedDateRange,
                        dropdownColor: AppColors.surfaceElevated,
                        icon: const Icon(Icons.calendar_today_rounded, size: 14),
                        style: const TextStyle(color: AppColors.primaryText, fontSize: 13),
                        items: dateRangeList.map((d) {
                          return DropdownMenuItem(value: d, child: Text(d));
                        }).toList(),
                        onChanged: (val) {
                          if (val != null) setState(() => _selectedDateRange = val);
                        },
                      ),
                    ),
                  ),
                  if (_searchFilter.isNotEmpty || _selectedOrderStatus != 'All Statuses' || _selectedDateRange != 'All Time')
                    TextButton.icon(
                      onPressed: () {
                        setState(() {
                          _searchFilter = '';
                          _selectedOrderStatus = 'All Statuses';
                          _selectedDateRange = 'All Time';
                        });
                      },
                      icon: const Icon(Icons.clear_rounded, size: 14),
                      label: const Text('Reset Filters', style: TextStyle(fontSize: 12)),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),

          // Customer Directory List
          Expanded(
            child: AppCard(
              padding: EdgeInsets.all(isMobile ? AppSpacing.md : AppSpacing.lg),
              child: filteredCustomers.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: const [
                          Icon(Icons.people_outline_rounded, size: 48, color: AppColors.mutedText),
                          SizedBox(height: AppSpacing.md),
                          Text('No matching customers found', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppColors.primaryText)),
                          SizedBox(height: AppSpacing.xs),
                          Text('Try adjusting your search criteria or register a new customer.', style: TextStyle(color: AppColors.secondaryText, fontSize: 13)),
                        ],
                      ),
                    )
                  : ListView.separated(
                      itemCount: filteredCustomers.length,
                      separatorBuilder: (context, index) => const Divider(color: AppColors.border),
                      itemBuilder: (context, index) {
                        final c = filteredCustomers[index];
                        final hasDue = c.outstandingBalance > 0;
                        final displayId = c.id.length > 8 ? c.id.substring(c.id.length - 8) : c.id;

                        return InkWell(
                          onTap: () => _openCustomerDetails(c),
                          borderRadius: BorderRadius.circular(8),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm, horizontal: AppSpacing.xs),
                            child: isMobile
                                ? Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          CircleAvatar(
                                            radius: 18,
                                            backgroundColor: AppColors.surface,
                                            child: Text(
                                              c.name.isEmpty ? '?' : c.name.substring(0, 1).toUpperCase(),
                                              style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.accent, fontSize: 14),
                                            ),
                                          ),
                                          const SizedBox(width: AppSpacing.md),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Row(
                                                  children: [
                                                    Flexible(
                                                      child: Text(
                                                        c.name,
                                                        style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.primaryText, fontSize: 15),
                                                        overflow: TextOverflow.ellipsis,
                                                      ),
                                                    ),
                                                    const SizedBox(width: 6),
                                                    Container(
                                                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                                      decoration: BoxDecoration(
                                                        color: AppColors.surfaceElevated,
                                                        borderRadius: BorderRadius.circular(4),
                                                        border: Border.all(color: AppColors.border),
                                                      ),
                                                      child: Text('#$displayId', style: const TextStyle(fontSize: 10, color: AppColors.secondaryText, fontFamily: 'monospace')),
                                                    ),
                                                  ],
                                                ),
                                                Text('${c.phone} • ${c.address.isEmpty ? c.city : c.address}', style: const TextStyle(color: AppColors.secondaryText, fontSize: 12)),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: AppSpacing.sm),
                                      Wrap(
                                        spacing: AppSpacing.sm,
                                        runSpacing: 4,
                                        crossAxisAlignment: WrapCrossAlignment.center,
                                        children: [
                                          Text(
                                            '${RegionalFormatter.formatCurrency(c.totalSpent)} (${c.totalOrdersCount} orders)',
                                            style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.accent, fontSize: 12),
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: (hasDue ? AppColors.warning : AppColors.accent).withValues(alpha: 0.15),
                                              borderRadius: BorderRadius.circular(4),
                                            ),
                                            child: Text(
                                              hasDue ? 'Due: ${RegionalFormatter.formatCurrency(c.outstandingBalance)}' : 'Settled',
                                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: hasDue ? AppColors.warning : AppColors.accent),
                                            ),
                                          ),
                                          if (c.isArchived)
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: AppColors.warning.withValues(alpha: 0.2),
                                                borderRadius: BorderRadius.circular(4),
                                              ),
                                              child: const Text('ARCHIVED', style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: AppColors.warning)),
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: AppSpacing.xs),
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.end,
                                        children: [
                                          if (c.isArchived)
                                            TextButton.icon(
                                              onPressed: () => _confirmUnarchiveCustomer(c),
                                              icon: const Icon(Icons.unarchive_rounded, size: 14),
                                              label: const Text('Restore', style: TextStyle(fontSize: 11)),
                                            )
                                          else
                                            IconButton(
                                              icon: const Icon(Icons.archive_outlined, size: 16, color: AppColors.mutedText),
                                              tooltip: 'Archive Customer',
                                              onPressed: () => _confirmArchiveCustomer(c),
                                            ),
                                          OutlinedButton(
                                            onPressed: () => _openCustomerDetails(c),
                                            style: OutlinedButton.styleFrom(
                                              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: 4),
                                              minimumSize: Size.zero,
                                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                            ),
                                            child: const Text('View Details', style: TextStyle(fontSize: 11)),
                                          ),
                                        ],
                                      ),
                                    ],
                                  )
                                : Row(
                                    children: [
                                      CircleAvatar(
                                        radius: 20,
                                        backgroundColor: AppColors.surface,
                                        child: Text(
                                          c.name.isEmpty ? '?' : c.name.substring(0, 1).toUpperCase(),
                                          style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.accent),
                                        ),
                                      ),
                                      const SizedBox(width: AppSpacing.md),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Text(c.name, style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.primaryText, fontSize: 15)),
                                                const SizedBox(width: 8),
                                                Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                  decoration: BoxDecoration(
                                                    color: AppColors.surfaceElevated,
                                                    borderRadius: BorderRadius.circular(4),
                                                    border: Border.all(color: AppColors.border),
                                                  ),
                                                  child: Text('#$displayId', style: const TextStyle(fontSize: 11, color: AppColors.secondaryText, fontFamily: 'monospace')),
                                                ),
                                                if (c.isArchived) ...[
                                                  const SizedBox(width: 8),
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                    decoration: BoxDecoration(
                                                      color: AppColors.warning.withValues(alpha: 0.2),
                                                      borderRadius: BorderRadius.circular(4),
                                                    ),
                                                    child: const Text('ARCHIVED', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppColors.warning)),
                                                  ),
                                                ],
                                              ],
                                            ),
                                            const SizedBox(height: 2),
                                            Text('${c.phone} • ${c.address.isEmpty ? c.city : c.address}', style: const TextStyle(color: AppColors.secondaryText, fontSize: 12)),
                                          ],
                                        ),
                                      ),
                                      // Balance Pill
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: (hasDue ? AppColors.warning : AppColors.accent).withValues(alpha: 0.15),
                                          borderRadius: BorderRadius.circular(6),
                                          border: Border.all(color: (hasDue ? AppColors.warning : AppColors.accent).withValues(alpha: 0.3)),
                                        ),
                                        child: Text(
                                          hasDue ? 'Due: ${RegionalFormatter.formatCurrency(c.outstandingBalance)}' : 'Settled',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold,
                                            color: hasDue ? AppColors.warning : AppColors.accent,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: AppSpacing.lg),
                                      Column(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        crossAxisAlignment: CrossAxisAlignment.end,
                                        children: [
                                          Text(RegionalFormatter.formatCurrency(c.totalSpent), style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.primaryText, fontSize: 14)),
                                          Text('${c.totalOrdersCount} Orders', style: const TextStyle(fontSize: 11, color: AppColors.secondaryText)),
                                        ],
                                      ),
                                      const SizedBox(width: AppSpacing.lg),
                                      if (c.isArchived)
                                        ElevatedButton.icon(
                                          onPressed: () => _confirmUnarchiveCustomer(c),
                                          icon: const Icon(Icons.unarchive_rounded, size: 16),
                                          label: const Text('Unarchive'),
                                          style: ElevatedButton.styleFrom(backgroundColor: AppColors.surfaceElevated),
                                        )
                                      else
                                        IconButton(
                                          icon: const Icon(Icons.archive_outlined, size: 18, color: AppColors.mutedText),
                                          tooltip: 'Archive Customer',
                                          onPressed: () => _confirmArchiveCustomer(c),
                                        ),
                                      const SizedBox(width: AppSpacing.sm),
                                      OutlinedButton(
                                        onPressed: () => _openCustomerDetails(c),
                                        child: const Text('View Details'),
                                      ),
                                    ],
                                  ),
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

class AddCustomerDialog extends ConsumerStatefulWidget {
  const AddCustomerDialog({super.key});

  @override
  ConsumerState<AddCustomerDialog> createState() => _AddCustomerDialogState();
}

class _AddCustomerDialogState extends ConsumerState<AddCustomerDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _whatsAppCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _cityCtrl = TextEditingController();

  bool _isSubmitting = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _whatsAppCtrl.dispose();
    _emailCtrl.dispose();
    _addressCtrl.dispose();
    _cityCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    if (_formKey.currentState!.validate()) {
      setState(() => _isSubmitting = true);
      final appState = ref.read(appStateProvider);
      final newCustomer = CustomerModel(
        id: 'cust_${_uuid.v4().substring(0, 8)}',
        shopId: appState.shopProfile.shopId,
        name: _nameCtrl.text.trim(),
        phone: _phoneCtrl.text.trim(),
        whatsApp: _whatsAppCtrl.text.trim().isEmpty ? _phoneCtrl.text.trim() : _whatsAppCtrl.text.trim(),
        email: _emailCtrl.text.trim(),
        address: _addressCtrl.text.trim(),
        city: _cityCtrl.text.trim().isEmpty ? appState.shopProfile.city : _cityCtrl.text.trim(),
      );

      final cleanPhone = newCustomer.phone.replaceAll(RegExp(r'\s+'), '');
      final existingMatch = cleanPhone.isNotEmpty
          ? appState.customers.cast<CustomerModel?>().firstWhere(
              (c) => c != null && c.phone.replaceAll(RegExp(r'\s+'), '') == cleanPhone,
              orElse: () => null,
            )
          : null;

      if (existingMatch != null) {
        if (mounted) {
          setState(() => _isSubmitting = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('A customer named "${existingMatch.name}" already exists with mobile "$cleanPhone".'),
              backgroundColor: AppColors.warning,
              action: SnackBarAction(
                label: 'View',
                textColor: Colors.white,
                onPressed: () {
                  Navigator.pop(context);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (ctx) => CustomerDetailsScreen(customer: existingMatch),
                    ),
                  );
                },
              ),
            ),
          );
        }
        return;
      }

      final added = ref.read(appStateProvider.notifier).addCustomer(
        newCustomer,
        apiClient: ref.read(apiClientProvider),
      );
      if (added) {
        if (mounted) Navigator.pop(context);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Customer ${newCustomer.name} added successfully!')),
          );
        }
      } else {
        if (mounted) {
          setState(() => _isSubmitting = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('A customer with mobile number "${newCustomer.phone}" already exists.')),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;

    return Dialog(
      backgroundColor: AppColors.surfaceElevated,
      shape: RoundedRectangleBorder(borderRadius: AppSpacing.borderRadiusLg, side: const BorderSide(color: AppColors.border)),
      child: Container(
        width: screenWidth > 550 ? 500 : screenWidth * 0.9,
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Add New Customer', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.primaryText)),
                const SizedBox(height: AppSpacing.lg),
                TextFormField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(labelText: 'Full Name *'),
                  validator: (val) => val == null || val.trim().isEmpty ? 'Customer name is required' : null,
                ),
                const SizedBox(height: AppSpacing.md),
                if (screenWidth < 500) ...[
                  TextFormField(
                    controller: _phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(labelText: 'Mobile Number *'),
                    validator: (val) {
                      if (val == null || val.trim().isEmpty) return 'Mobile is required';
                      if (val.trim().length < 10) return 'Enter valid 10-digit mobile';
                      return null;
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: _whatsAppCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(labelText: 'WhatsApp Number'),
                  ),
                ] else
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _phoneCtrl,
                          keyboardType: TextInputType.phone,
                          decoration: const InputDecoration(labelText: 'Mobile Number *'),
                          validator: (val) {
                            if (val == null || val.trim().isEmpty) return 'Mobile is required';
                            if (val.trim().length < 10) return 'Enter valid 10-digit mobile';
                            return null;
                          },
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: TextFormField(
                          controller: _whatsAppCtrl,
                          keyboardType: TextInputType.phone,
                          decoration: const InputDecoration(labelText: 'WhatsApp Number'),
                        ),
                      ),
                    ],
                  ),
                const SizedBox(height: AppSpacing.md),
                TextFormField(
                  controller: _emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Email Address'),
                ),
                const SizedBox(height: AppSpacing.md),
                if (screenWidth < 500) ...[
                  TextFormField(controller: _addressCtrl, decoration: const InputDecoration(labelText: 'Address')),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(controller: _cityCtrl, decoration: const InputDecoration(labelText: 'City')),
                ] else
                  Row(
                    children: [
                      Expanded(child: TextFormField(controller: _addressCtrl, decoration: const InputDecoration(labelText: 'Address'))),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(child: TextFormField(controller: _cityCtrl, decoration: const InputDecoration(labelText: 'City'))),
                    ],
                  ),
                const SizedBox(height: AppSpacing.xl),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
                    const SizedBox(width: AppSpacing.md),
                    ElevatedButton(onPressed: _submit, child: const Text('Save Customer')),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
