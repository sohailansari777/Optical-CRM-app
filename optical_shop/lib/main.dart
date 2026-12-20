import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'app/app.dart';
import 'firebase_options.dart';

void main() async {
  // Ensure framework bindings are initialized before calling async platform services
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize localized date formatting for Indian English locale
  await initializeDateFormatting('en_IN', null);

  // Initialize Firebase Core exactly once before runApp()
  try {
    if (DefaultFirebaseOptions.isConfigured) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    } else {
      debugPrint('[OptiManager] Notice: Running with default Firebase configuration.');
      debugPrint('[OptiManager] To configure credentials, run: flutterfire configure --project=optical-shop-57487');
      try {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
      } catch (e) {
        debugPrint('[OptiManager] Firebase initialization note: $e');
      }
    }
  } catch (e) {
    debugPrint('[OptiManager] Firebase initialization notice: $e');
  }

  runApp(const ProviderScope(child: OptiManagerApp()));
}
