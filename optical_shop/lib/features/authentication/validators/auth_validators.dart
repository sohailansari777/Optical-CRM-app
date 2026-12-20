/// Pure frontend form validation helpers for OptiCare authentication.
class AuthValidators {
  static String? validateIdentifier(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Email or mobile number is required.';
    }
    return null;
  }

  static String? validateFullName(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Full Name is required.';
    }
    if (trimmed.length < 2) {
      return 'Please enter your full name.';
    }
    return null;
  }

  static String? validateShopName(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Shop Name is required.';
    }
    return null;
  }

  static String? validateEmail(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Email address is required.';
    }
    final emailRegex = RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$');
    if (!emailRegex.hasMatch(trimmed)) {
      return 'Please enter a valid email address.';
    }
    return null;
  }

  static String? validateMobile(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Mobile number is required.';
    }
    if (trimmed.length < 7) {
      return 'Please enter a valid mobile number.';
    }
    return null;
  }

  static String? validatePassword(String? value) {
    final text = value ?? '';
    if (text.isEmpty) {
      return 'Password is required.';
    }
    if (text.length < 8) {
      return 'Password must be at least 8 characters.';
    }
    return null;
  }

  static String? validateConfirmPassword(String? value, String password) {
    final text = value ?? '';
    if (text.isEmpty) {
      return 'Please confirm your password.';
    }
    if (text != password) {
      return 'Passwords do not match.';
    }
    return null;
  }
}
