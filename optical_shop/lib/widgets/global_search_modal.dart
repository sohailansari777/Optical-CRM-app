import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/app_state_provider.dart';
import '../data/models/order_model.dart';
import '../core/theme/app_theme.dart';
import 'status_badge.dart';

class GlobalSearchModal extends ConsumerStatefulWidget {
  const GlobalSearchModal({super.key});

  @override
  ConsumerState<GlobalSearchModal> createState() => _GlobalSearchModalState();
}

class _GlobalSearchModalState extends ConsumerState<GlobalSearchModal> {
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appState = ref.watch(appStateProvider);
    final query = _searchController.text.trim().toLowerCase();

    final matchedCustomers = query.isEmpty
        ? []
        : appState.customers.where((c) =>
            c.name.toLowerCase().contains(query) ||
            c.phone.contains(query) ||
            c.email.toLowerCase().contains(query)).toList();

    final matchedOrders = query.isEmpty
        ? []
        : appState.orders.where((o) =>
            o.invoiceNumber.toLowerCase().contains(query) ||
            o.customerName.toLowerCase().contains(query) ||
            o.customerPhone.contains(query)).toList();

    final matchedFrames = query.isEmpty
        ? []
        : appState.frames.where((f) =>
            f.name.toLowerCase().contains(query) ||
            f.sku.toLowerCase().contains(query) ||
            f.brand.toLowerCase().contains(query)).toList();

    return Dialog(
      backgroundColor: AppTheme.cardDark,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppTheme.cardBorderDark),
      ),
      child: Container(
        width: 650,
        height: 520,
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header Search Input
            TextField(
              controller: _searchController,
              autofocus: true,
              style: const TextStyle(fontSize: 16, color: Colors.white),
              decoration: InputDecoration(
                hintText: 'Type to search customers, orders, frames, lenses...',
                prefixIcon: const Icon(Icons.search_rounded, color: AppTheme.accentCyan),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.clear_rounded, color: Colors.grey),
                  onPressed: () {
                    _searchController.clear();
                    setState(() {});
                  },
                ),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 16),

            // Search Results List
            Expanded(
              child: query.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.manage_search_rounded, size: 48, color: Colors.grey[700]),
                          const SizedBox(height: 10),
                          const Text(
                            'Search across your optical shop database',
                            style: TextStyle(color: Colors.grey),
                          ),
                        ],
                      ),
                    )
                  : ListView(
                      children: [
                        if (matchedCustomers.isNotEmpty) ...[
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 6),
                            child: Text('CUSTOMERS', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: AppTheme.accentCyan)),
                          ),
                          ...matchedCustomers.map((c) => ListTile(
                                leading: const CircleAvatar(
                                  backgroundColor: AppTheme.secondaryNavy,
                                  child: Icon(Icons.person, color: Colors.white),
                                ),
                                title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
                                subtitle: Text('${c.phone} • Spent: ₹${c.totalSpent.toStringAsFixed(0)}'),
                                trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: Colors.grey),
                                onTap: () => Navigator.pop(context),
                              )),
                        ],
                        if (matchedOrders.isNotEmpty) ...[
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 6),
                            child: Text('ORDERS & INVOICES', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: AppTheme.accentCyan)),
                          ),
                          ...matchedOrders.map((o) => ListTile(
                                leading: const CircleAvatar(
                                  backgroundColor: AppTheme.secondaryNavy,
                                  child: Icon(Icons.receipt, color: AppTheme.accentTeal),
                                ),
                                title: Text('${o.invoiceNumber} — ${o.customerName}', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
                                subtitle: Text('Total: ₹${o.netTotal.toStringAsFixed(0)} • Paid: ₹${o.paidAmount.toStringAsFixed(0)}'),
                                trailing: o.paymentStatus == PaymentStatus.paid ? StatusBadge.paid() : StatusBadge.partial(),
                                onTap: () => Navigator.pop(context),
                              )),
                        ],
                        if (matchedFrames.isNotEmpty) ...[
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 6),
                            child: Text('FRAMES', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: AppTheme.accentCyan)),
                          ),
                          ...matchedFrames.map((f) => ListTile(
                                leading: const CircleAvatar(
                                  backgroundColor: AppTheme.secondaryNavy,
                                  child: Icon(Icons.remove_red_eye, color: Colors.white70),
                                ),
                                title: Text('${f.brand} ${f.name}', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
                                subtitle: Text('SKU: ${f.sku} • Stock: ${f.stockQuantity} • Price: ₹${f.sellingPrice.toStringAsFixed(0)}'),
                                trailing: f.isLowStock ? StatusBadge.lowStock() : StatusBadge.inStock(),
                                onTap: () => Navigator.pop(context),
                              )),
                        ],
                        if (matchedCustomers.isEmpty && matchedOrders.isEmpty && matchedFrames.isEmpty)
                          const Padding(
                            padding: EdgeInsets.all(40),
                            child: Center(
                              child: Text('No results found.', style: TextStyle(color: Colors.grey)),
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
