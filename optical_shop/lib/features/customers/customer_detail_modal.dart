import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/models/customer_model.dart';
import '../../data/models/prescription_model.dart';
import '../../providers/app_state_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/regional_formatter.dart';

class CustomerDetailModal extends ConsumerStatefulWidget {
  final CustomerModel customer;

  const CustomerDetailModal({
    super.key,
    required this.customer,
  });

  @override
  ConsumerState<CustomerDetailModal> createState() => _CustomerDetailModalState();
}

class _CustomerDetailModalState extends ConsumerState<CustomerDetailModal> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _isEditingRx = false;

  // Controllers for editing optical prescription
  final _rSph = TextEditingController();
  final _rCyl = TextEditingController();
  final _rAxis = TextEditingController();
  final _rAdd = TextEditingController();
  final _rPd = TextEditingController();

  final _lSph = TextEditingController();
  final _lCyl = TextEditingController();
  final _lAxis = TextEditingController();
  final _lAdd = TextEditingController();
  final _lPd = TextEditingController();

  final _docName = TextEditingController();
  final _notes = TextEditingController();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _populateRxFields();
  }

  void _populateRxFields() {
    final rx = widget.customer.prescription;
    if (rx != null) {
      _rSph.text = rx.rightEye.sph;
      _rCyl.text = rx.rightEye.cyl;
      _rAxis.text = rx.rightEye.axis.replaceAll('°', '').trim();
      _rAdd.text = rx.rightEye.add;
      _rPd.text = rx.rightEye.pd;

      _lSph.text = rx.leftEye.sph;
      _lCyl.text = rx.leftEye.cyl;
      _lAxis.text = rx.leftEye.axis.replaceAll('°', '').trim();
      _lAdd.text = rx.leftEye.add;
      _lPd.text = rx.leftEye.pd;

      _docName.text = rx.doctorName;
      _notes.text = rx.notes;
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _rSph.dispose();
    _rCyl.dispose();
    _rAxis.dispose();
    _rAdd.dispose();
    _rPd.dispose();
    _lSph.dispose();
    _lCyl.dispose();
    _lAxis.dispose();
    _lAdd.dispose();
    _lPd.dispose();
    _docName.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _savePrescription() {
    final rAxis = _rAxis.text.trim();
    if (rAxis.isNotEmpty) {
      final val = int.tryParse(rAxis);
      if (val == null || val < 0 || val > 180) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Right Eye Axis must be a numeric value between 0 and 180.')),
        );
        return;
      }
    }

    final lAxis = _lAxis.text.trim();
    if (lAxis.isNotEmpty) {
      final val = int.tryParse(lAxis);
      if (val == null || val < 0 || val > 180) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Left Eye Axis must be a numeric value between 0 and 180.')),
        );
        return;
      }
    }

    final newRx = PrescriptionModel(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      customerId: widget.customer.id,
      rightEye: EyeMetrics(
        sph: _rSph.text.trim(),
        cyl: _rCyl.text.trim(),
        axis: rAxis,
        add: _rAdd.text.trim(),
        pd: _rPd.text.trim(),
      ),
      leftEye: EyeMetrics(
        sph: _lSph.text.trim(),
        cyl: _lCyl.text.trim(),
        axis: lAxis,
        add: _lAdd.text.trim(),
        pd: _lPd.text.trim(),
      ),
      doctorName: _docName.text.trim(),
      notes: _notes.text.trim(),
    );

    ref.read(appStateProvider.notifier).updatePrescription(widget.customer.id, newRx);

    setState(() => _isEditingRx = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Prescription updated & saved to history!')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.customer;
    final rx = c.prescription;

    return Dialog(
      backgroundColor: AppTheme.cardDark,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: AppTheme.cardBorderDark),
      ),
      child: Container(
        width: 750,
        height: 620,
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            // Top Customer Profile Bar
            Row(
              children: [
                CircleAvatar(
                  radius: 26,
                  backgroundColor: AppTheme.accentCyan,
                  child: Text(
                    c.name.trim().isEmpty ? '?' : c.name.trim().substring(0, 1).toUpperCase(),
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.black),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(c.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white)),
                          if (c.isArchived) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.amber.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Text('ARCHIVED', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.amber)),
                            ),
                          ],
                        ],
                      ),
                      Text('${c.phone} • ${c.email}', style: TextStyle(color: Colors.grey[400], fontSize: 13)),
                      Text('${c.address}, ${c.city}', style: TextStyle(color: Colors.grey[500], fontSize: 12)),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('Total Spent: ₹${c.totalSpent.toStringAsFixed(0)}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.accentTeal)),
                    Text('Orders: ${c.totalOrdersCount}', style: const TextStyle(fontSize: 12, color: Colors.grey)),
                  ],
                ),
                const SizedBox(width: 12),
                IconButton(
                  icon: const Icon(Icons.close_rounded, color: Colors.grey),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Tab Bar Navigation
            TabBar(
              controller: _tabController,
              indicatorColor: AppTheme.accentCyan,
              labelColor: AppTheme.accentCyan,
              unselectedLabelColor: Colors.grey,
              tabs: const [
                Tab(text: 'Current Prescription'),
                Tab(text: 'Prescription History'),
                Tab(text: 'Purchase History'),
              ],
            ),
            const SizedBox(height: 16),

            // Tab Views
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  // Tab 1: Current Prescription Details / Editor
                  SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              rx != null ? 'Doctor: ${rx.doctorName}' : 'No Prescription Recorded',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.white),
                            ),
                            ElevatedButton.icon(
                              onPressed: () {
                                setState(() => _isEditingRx = !_isEditingRx);
                              },
                              icon: Icon(_isEditingRx ? Icons.cancel : Icons.edit_note_rounded, size: 16),
                              label: Text(_isEditingRx ? 'Cancel Edit' : 'Edit Prescription'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),

                        if (!_isEditingRx) ...[
                          // Read-Only Prescription Grid
                          _buildRxReadView(rx),
                        ] else ...[
                          // Editable Prescription Fields
                          _buildRxEditorView(),
                        ],
                      ],
                    ),
                  ),

                  // Tab 2: Prescription History
                  c.prescriptionHistory.isEmpty
                      ? const Center(child: Text('No historical prescriptions.', style: TextStyle(color: Colors.grey)))
                      : ListView.builder(
                          itemCount: c.prescriptionHistory.length,
                          itemBuilder: (context, idx) {
                            final oldRx = c.prescriptionHistory[idx];
                            return Card(
                              margin: const EdgeInsets.only(bottom: 12),
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Prescription Date: ${oldRx.date.day}/${oldRx.date.month}/${oldRx.date.year} (Doctor: ${oldRx.doctorName})',
                                        style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.accentCyan, fontSize: 12)),
                                    const SizedBox(height: 8),
                                    _buildEyeRowText('RIGHT EYE (OD)', oldRx.rightEye),
                                    const SizedBox(height: 4),
                                    _buildEyeRowText('LEFT EYE (OS)', oldRx.leftEye),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),

                  // Tab 3: Purchase History
                  Consumer(
                    builder: (context, ref, child) {
                      final appState = ref.watch(appStateProvider);
                      final customerOrders = appState.orders.where((o) =>
                        o.customerId == c.id ||
                        (o.customerName.trim().isNotEmpty && o.customerName.toLowerCase() == c.name.toLowerCase()) ||
                        (c.phone.isNotEmpty && o.customerPhone == c.phone)
                      ).toList();

                      if (customerOrders.isEmpty) {
                        return const Center(
                          child: Text('No order history recorded for this customer yet.', style: TextStyle(color: Colors.grey)),
                        );
                      }

                      return ListView.separated(
                        itemCount: customerOrders.length,
                        separatorBuilder: (context, index) => const SizedBox(height: 10),
                        itemBuilder: (context, idx) {
                          final o = customerOrders[idx];
                          return Card(
                            color: AppTheme.secondaryNavy,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                              side: BorderSide(color: o.isCancelled ? Colors.red.withValues(alpha: 0.4) : AppTheme.cardBorderDark),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text('#${o.invoiceNumber}', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white, fontSize: 14)),
                                      Row(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: o.isCancelled ? Colors.red.withValues(alpha: 0.2) : Colors.cyan.withValues(alpha: 0.2),
                                              borderRadius: BorderRadius.circular(4),
                                            ),
                                            child: Text(
                                              o.orderStatusText.toUpperCase(),
                                              style: TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.bold,
                                                color: o.isCancelled ? Colors.red : Colors.cyan,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: Colors.green.withValues(alpha: 0.2),
                                              borderRadius: BorderRadius.circular(4),
                                            ),
                                            child: Text(
                                              o.paymentStatusText.toUpperCase(),
                                              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.greenAccent),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'Date: ${RegionalFormatter.formatDate(o.orderDate)} • Total: ${RegionalFormatter.formatCurrency(o.netTotal)} • Collected: ${RegionalFormatter.formatCurrency(o.paidAmount)} • Balance: ${RegionalFormatter.formatCurrency(o.remainingAmount)}',
                                    style: TextStyle(color: Colors.grey[300], fontSize: 12),
                                  ),
                                  if (o.frameName.isNotEmpty || o.lensName.isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      'Items: ${[if (o.frameName.isNotEmpty) o.frameName, if (o.lensName.isNotEmpty) o.lensName].join(" + ")}',
                                      style: TextStyle(color: Colors.grey[400], fontSize: 11),
                                    ),
                                  ],
                                  if (o.isCancelled && o.cancellation != null) ...[
                                    const SizedBox(height: 6),
                                    Text(
                                      'Cancellation Reason: ${o.cancellation!.reason} • Actual Loss: ${RegionalFormatter.formatCurrency(o.cancellation!.actualLoss)}',
                                      style: const TextStyle(color: Colors.redAccent, fontSize: 11, fontStyle: FontStyle.italic),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRxReadView(PrescriptionModel? rx) {
    if (rx == null) {
      return const Padding(
        padding: EdgeInsets.all(30),
        child: Center(child: Text('Click Edit Prescription to enter optical values.', style: TextStyle(color: Colors.grey))),
      );
    }
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppTheme.secondaryNavy,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.cardBorderDark),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('RIGHT EYE (OD)', style: TextStyle(fontWeight: FontWeight.bold, color: AppTheme.accentCyan, fontSize: 13)),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _buildMetricCell('SPH', rx.rightEye.sph),
                  _buildMetricCell('CYL', rx.rightEye.cyl),
                  _buildMetricCell('AXIS (°)', rx.rightEye.axis),
                  _buildMetricCell('ADD', rx.rightEye.add),
                  _buildMetricCell('PD', rx.rightEye.pd),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppTheme.secondaryNavy,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.cardBorderDark),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('LEFT EYE (OS)', style: TextStyle(fontWeight: FontWeight.bold, color: AppTheme.accentTeal, fontSize: 13)),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _buildMetricCell('SPH', rx.leftEye.sph),
                  _buildMetricCell('CYL', rx.leftEye.cyl),
                  _buildMetricCell('AXIS (°)', rx.leftEye.axis),
                  _buildMetricCell('ADD', rx.leftEye.add),
                  _buildMetricCell('PD', rx.leftEye.pd),
                ],
              ),
            ],
          ),
        ),
        if (rx.notes.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text('Notes: ${rx.notes}', style: TextStyle(color: Colors.grey[300], fontSize: 13)),
        ],
      ],
    );
  }

  Widget _buildRxEditorView() {
    return Column(
      children: [
        TextField(
          controller: _docName,
          decoration: const InputDecoration(labelText: 'Prescribing Doctor Name'),
        ),
        const SizedBox(height: 12),
        const Text('Right Eye (OD)', style: TextStyle(fontWeight: FontWeight.bold, color: AppTheme.accentCyan)),
        const SizedBox(height: 6),
        LayoutBuilder(
          builder: (context, constraints) {
            final rFields = [
              TextField(controller: _rSph, decoration: const InputDecoration(labelText: 'SPH')),
              TextField(controller: _rCyl, decoration: const InputDecoration(labelText: 'CYL')),
              TextField(
                controller: _rAxis,
                keyboardType: const TextInputType.numberWithOptions(decimal: false, signed: false),
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(3),
                ],
                decoration: const InputDecoration(labelText: 'Axis (°)', hintText: '0–180'),
              ),
              TextField(controller: _rAdd, decoration: const InputDecoration(labelText: 'ADD')),
              TextField(controller: _rPd, decoration: const InputDecoration(labelText: 'PD')),
            ];
            if (constraints.maxWidth < 520) {
              return Column(
                children: [
                  Row(children: [Expanded(child: rFields[0]), const SizedBox(width: 8), Expanded(child: rFields[1]), const SizedBox(width: 8), Expanded(child: rFields[2])]),
                  const SizedBox(height: 8),
                  Row(children: [Expanded(child: rFields[3]), const SizedBox(width: 8), Expanded(child: rFields[4])]),
                ],
              );
            }
            return Row(
              children: [
                for (int i = 0; i < rFields.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(child: rFields[i]),
                ],
              ],
            );
          },
        ),
        const SizedBox(height: 12),
        const Text('Left Eye (OS)', style: TextStyle(fontWeight: FontWeight.bold, color: AppTheme.accentTeal)),
        const SizedBox(height: 6),
        LayoutBuilder(
          builder: (context, constraints) {
            final lFields = [
              TextField(controller: _lSph, decoration: const InputDecoration(labelText: 'SPH')),
              TextField(controller: _lCyl, decoration: const InputDecoration(labelText: 'CYL')),
              TextField(
                controller: _lAxis,
                keyboardType: const TextInputType.numberWithOptions(decimal: false, signed: false),
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(3),
                ],
                decoration: const InputDecoration(labelText: 'Axis (°)', hintText: '0–180'),
              ),
              TextField(controller: _lAdd, decoration: const InputDecoration(labelText: 'ADD')),
              TextField(controller: _lPd, decoration: const InputDecoration(labelText: 'PD')),
            ];
            if (constraints.maxWidth < 520) {
              return Column(
                children: [
                  Row(children: [Expanded(child: lFields[0]), const SizedBox(width: 8), Expanded(child: lFields[1]), const SizedBox(width: 8), Expanded(child: lFields[2])]),
                  const SizedBox(height: 8),
                  Row(children: [Expanded(child: lFields[3]), const SizedBox(width: 8), Expanded(child: lFields[4])]),
                ],
              );
            }
            return Row(
              children: [
                for (int i = 0; i < lFields.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(child: lFields[i]),
                ],
              ],
            );
          },
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _notes,
          decoration: const InputDecoration(labelText: 'Clinical Notes & Lens Recommendations'),
        ),
        const SizedBox(height: 16),
        ElevatedButton(
          onPressed: _savePrescription,
          style: ElevatedButton.styleFrom(minimumSize: const Size(double.infinity, 45)),
          child: const Text('Save Prescription to Customer History'),
        ),
      ],
    );
  }

  Widget _buildMetricCell(String label, String val) {
    return Column(
      children: [
        Text(label, style: const TextStyle(fontSize: 10, color: Colors.grey, fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Text(val.isEmpty ? '—' : val, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
      ],
    );
  }

  Widget _buildEyeRowText(String eye, EyeMetrics m) {
    final axisStr = m.axis.isEmpty ? '—' : (m.axis.contains('°') ? m.axis : '${m.axis}°');
    return Text('$eye: SPH ${m.sph} | CYL ${m.cyl} | AXIS $axisStr | ADD ${m.add} | PD ${m.pd}',
        style: const TextStyle(fontSize: 12, color: Colors.grey));
  }
}
