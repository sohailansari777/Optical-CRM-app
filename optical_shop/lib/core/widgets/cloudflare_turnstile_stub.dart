import 'package:flutter/widgets.dart';

/// Non-web placeholder for Cloudflare Turnstile widget.
class CloudflareTurnstileWidget extends StatelessWidget {
  final ValueChanged<String?> onTokenChanged;

  const CloudflareTurnstileWidget({
    super.key,
    required this.onTokenChanged,
  });

  @override
  Widget build(BuildContext context) {
    return const SizedBox.shrink();
  }
}
