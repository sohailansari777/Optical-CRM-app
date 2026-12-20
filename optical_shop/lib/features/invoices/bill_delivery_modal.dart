import 'package:flutter/material.dart';
import '../../data/models/order_model.dart';
import 'whatsapp_share_modal.dart';

/// Bill delivery modal that provides the functional WhatsApp Bill Sharing composer.
class BillDeliveryModal extends StatelessWidget {
  final OrderModel order;

  const BillDeliveryModal({
    super.key,
    required this.order,
  });

  @override
  Widget build(BuildContext context) {
    return WhatsAppShareModal(order: order);
  }
}
