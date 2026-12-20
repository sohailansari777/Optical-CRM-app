class MarketingTemplate {
  final String id;
  final String title;
  final String category; // Festival, New Collection, Eye Checkup, Discount, Personal
  final String messageBody;

  MarketingTemplate({
    required this.id,
    required this.title,
    required this.category,
    required this.messageBody,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is MarketingTemplate && other.id == id);

  @override
  int get hashCode => id.hashCode;
}

class CampaignModel {
  final String id;
  final String shopId;
  final String title;
  final String targetSegment; // All Customers, New Customers, Inactive > 90 Days, High Value
  final String messageContent;
  final int totalRecipients;
  final int sentCount;
  final int failedCount;
  final DateTime createdAt;

  CampaignModel({
    required this.id,
    required this.shopId,
    required this.title,
    required this.targetSegment,
    required this.messageContent,
    required this.totalRecipients,
    required this.sentCount,
    required this.failedCount,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();
}
