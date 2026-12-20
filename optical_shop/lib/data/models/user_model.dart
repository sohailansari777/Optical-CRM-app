enum UserRole { owner, manager, staff }

class UserModel {
  final String id;
  final String shopId;
  final String name;
  final String email;
  final String phone;
  final UserRole role;

  UserModel({
    required this.id,
    required this.shopId,
    required this.name,
    required this.email,
    required this.phone,
    required this.role,
  });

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

  bool canAccess(String feature) {
    if (role == UserRole.owner) return true;
    if (role == UserRole.manager) {
      return ['dashboard', 'customers', 'sales', 'lenses', 'frames', 'inventory', 'marketing', 'reports', 'invoices', 'staff', 'ai_assistant'].contains(feature);
    }
    // Staff role
    return ['customers', 'sales', 'lenses', 'frames', 'invoices', 'ai_assistant'].contains(feature);
  }
}
