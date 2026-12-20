import 'dart:js_interop';
import 'dart:ui_web' as ui_web;
import 'package:flutter/material.dart';
import '../config/app_config.dart';

@JS('document.createElement')
external JSObject _createDomElement(String tagName);

@JS('window.optiRenderTurnstile')
external void _optiRenderTurnstile(
  JSObject container,
  String siteKey,
  JSFunction onSuccess,
  JSFunction onExpired,
);

/// Web implementation of Cloudflare Turnstile widget using HtmlElementView.
/// Renders nothing if [AppConfig.turnstileSiteKey] is empty.
class CloudflareTurnstileWidget extends StatefulWidget {
  final ValueChanged<String?> onTokenChanged;

  const CloudflareTurnstileWidget({
    super.key,
    required this.onTokenChanged,
  });

  @override
  State<CloudflareTurnstileWidget> createState() =>
      _CloudflareTurnstileWidgetState();
}

class _CloudflareTurnstileWidgetState extends State<CloudflareTurnstileWidget> {
  static int _counter = 0;
  late final String _viewType;

  @override
  void initState() {
    super.initState();
    _counter += 1;
    _viewType = 'cf-turnstile-view-$_counter';

    final siteKey = AppConfig.turnstileSiteKey;
    if (siteKey.isEmpty) return;

    ui_web.platformViewRegistry.registerViewFactory(_viewType, (int viewId) {
      final container = _createDomElement('div');
      Future.microtask(() {
        try {
          _optiRenderTurnstile(
            container,
            siteKey,
            ((JSString token) {
              if (mounted) widget.onTokenChanged(token.toDart);
            }).toJS,
            (() {
              if (mounted) widget.onTokenChanged(null);
            }).toJS,
          );
        } catch (_) {
          // Ignore if Turnstile script has not loaded yet
        }
      });
      return container;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (AppConfig.turnstileSiteKey.isEmpty) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: SizedBox(
        height: 70,
        child: HtmlElementView(viewType: _viewType),
      ),
    );
  }
}
