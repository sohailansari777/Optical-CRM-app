import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../../firebase_options.dart';

/// Exception thrown when Firebase is not properly configured.
class FirebaseConfigException implements Exception {
  final String message;
  const FirebaseConfigException(this.message);

  @override
  String toString() => message;
}

/// Contract for Firebase Google Authentication operations.
abstract class IFirebaseAuthService {
  Future<void> initialize();
  Future<String?> signInWithGoogle();
  Future<Map<String, String>?> registerWithEmailAndPassword({
    required String email,
    required String password,
  });
  Future<void> signOut();
  String? get currentFirebaseUid;
  String? get currentEmail;
  bool get isFirebaseAvailable;
}

/// Production implementation of [IFirebaseAuthService] using Firebase Auth and Google Sign-In.
class FirebaseAuthService implements IFirebaseAuthService {
  final FirebaseAuth? _injectedAuth;
  final GoogleSignIn? _injectedGoogleSignIn;
  bool _isInitialized = false;

  FirebaseAuthService({
    FirebaseAuth? firebaseAuth,
    GoogleSignIn? googleSignIn,
  })  : _injectedAuth = firebaseAuth,
        _injectedGoogleSignIn = googleSignIn;

  FirebaseAuth? get _auth {
    if (_injectedAuth != null) return _injectedAuth;
    if (Firebase.apps.isNotEmpty) {
      return FirebaseAuth.instance;
    }
    return null;
  }

  GoogleSignIn get _googleSignIn {
    if (_injectedGoogleSignIn != null) return _injectedGoogleSignIn;
    return GoogleSignIn(scopes: ['email', 'profile']);
  }

  @override
  bool get isFirebaseAvailable =>
      Firebase.apps.isNotEmpty && DefaultFirebaseOptions.isConfigured;

  @override
  String? get currentFirebaseUid => _auth?.currentUser?.uid;

  @override
  String? get currentEmail => _auth?.currentUser?.email;

  /// Initializes Firebase Core gracefully if not already initialized.
  @override
  Future<void> initialize() async {
    if (_isInitialized) return;

    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
      }
      _isInitialized = true;
    } catch (e) {
      debugPrint('[OptiManager Firebase] Warning during initialization: $e');
      _isInitialized = true;
    }
  }

  /// Triggers the Google Sign-In flow, exchanges credentials with Firebase,
  /// and returns the trusted Firebase ID token.
  /// 
  /// On Flutter Web: Uses native Firebase popup flow via [signInWithPopup].
  /// On Native Mobile (Android/iOS): Uses [GoogleSignIn] with [signInWithCredential].
  /// 
  /// Returns `null` if the user dismissed or cancelled the Google dialog.
  @override
  Future<String?> signInWithGoogle() async {
    if (Firebase.apps.isEmpty) {
      await initialize();
    }

    if (!DefaultFirebaseOptions.isConfigured && kIsWeb) {
      throw const FirebaseConfigException(
        'Firebase Web configuration is incomplete for project optical-shop-57487. '
        'Run "flutterfire configure --project=optical-shop-57487" to configure credentials.',
      );
    }

    final auth = _auth;
    if (auth == null) {
      throw const FirebaseConfigException(
        'Firebase Authentication is unavailable because Firebase Core is not initialized.',
      );
    }

    try {
      if (kIsWeb) {
        // Flutter Web: Supported Google popup flow using GoogleAuthProvider
        final GoogleAuthProvider googleProvider = GoogleAuthProvider();
        googleProvider.addScope('email');
        googleProvider.addScope('profile');

        final UserCredential userCredential = await auth.signInWithPopup(googleProvider);
        final User? firebaseUser = userCredential.user;

        if (firebaseUser == null) {
          throw Exception('Firebase authentication returned an empty user profile.');
        }

        final String? idToken = await firebaseUser.getIdToken(true);
        if (idToken == null || idToken.isEmpty) {
          throw Exception('Failed to obtain a valid Firebase ID token.');
        }

        return idToken;
      } else {
        // Native Mobile: Supported GoogleSignIn flow
        final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();
        if (googleUser == null) {
          // User cancelled the sign-in modal
          return null;
        }

        final GoogleSignInAuthentication googleAuth = await googleUser.authentication;
        final AuthCredential credential = GoogleAuthProvider.credential(
          accessToken: googleAuth.accessToken,
          idToken: googleAuth.idToken,
        );

        final UserCredential userCredential = await auth.signInWithCredential(credential);
        final User? firebaseUser = userCredential.user;

        if (firebaseUser == null) {
          throw Exception('Firebase authentication returned an empty user profile.');
        }

        final String? idToken = await firebaseUser.getIdToken(true);
        if (idToken == null || idToken.isEmpty) {
          throw Exception('Failed to obtain a valid Firebase ID token.');
        }

        return idToken;
      }
    } on FirebaseAuthException catch (e) {
      debugPrint('[OptiManager Firebase] FirebaseAuthException: ${e.code} - ${e.message}');
      if (e.code == 'popup-closed-by-user' ||
          e.code == 'cancelled' ||
          e.code == 'cancelled-popup-request') {
        // Graceful cancellation by user
        return null;
      }
      if (e.code == 'popup-blocked') {
        throw Exception(
          'Google Sign-In popup was blocked by the browser. Please allow popups for localhost:8080.',
        );
      }
      if (e.code == 'unauthorized-domain') {
        throw Exception(
          'This domain is not authorized in Firebase Console (Authentication > Settings > Authorized domains).',
        );
      }
      if (e.code == 'api-key-not-valid' || e.code == 'invalid-api-key') {
        throw const FirebaseConfigException(
          'Invalid Firebase API key in firebase_options.dart. Please verify your project configuration.',
        );
      }
      rethrow;
    } on PlatformException catch (e) {
      if (e.code == 'sign_in_canceled' || e.code == 'popup_closed_by_user') {
        return null;
      }
      debugPrint('[OptiManager Firebase] Google Sign-In PlatformException: ${e.code} - ${e.message}');
      rethrow;
    } catch (e) {
      debugPrint('[OptiManager Firebase] Google Sign-In Error: $e');
      rethrow;
    }
  }

  /// Creates an account with Firebase Authentication using email and password,
  /// returning the trusted Firebase UID and ID token.
  /// Gracefully returns null if Firebase is unavailable or not configured.
  @override
  Future<Map<String, String>?> registerWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    final auth = _auth;
    if (auth == null || !DefaultFirebaseOptions.isConfigured) {
      return null;
    }

    try {
      final userCredential = await auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final user = userCredential.user;
      if (user != null) {
        final idToken = await user.getIdToken();
        return {
          'uid': user.uid,
          if (idToken != null && idToken.isNotEmpty) 'idToken': idToken,
        };
      }
      return null;
    } on FirebaseAuthException catch (e) {
      debugPrint('[OptiManager Firebase] Registration notice: ${e.code} - ${e.message}');
      if (e.code == 'email-already-in-use') {
        throw Exception('An account with this email address already exists in Firebase.');
      }
      return null;
    } catch (e) {
      debugPrint('[OptiManager Firebase] Notice during registration: $e');
      return null;
    }
  }

  /// Signs out of both Firebase Authentication and Google Sign-In,
  /// clearing client-side credentials.
  @override
  Future<void> signOut() async {
    try {
      if (Firebase.apps.isNotEmpty) {
        await _auth?.signOut();
      }
      if (!kIsWeb) {
        await _googleSignIn.signOut();
      }
    } catch (e) {
      debugPrint('[OptiManager Firebase] Error during sign-out: $e');
    }
  }
}
