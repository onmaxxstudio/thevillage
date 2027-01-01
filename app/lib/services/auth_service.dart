import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../firebase_options.dart';
import 'profile_service.dart';
import 'anonymous_identity_service.dart';
import 'notification_service.dart';
import 'site_analytics.dart';

/// Existing onboarding writes a private census-consent receipt only after
/// all three required promises are checked. Either consent choice is valid;
/// recognizing onboarding must never opt a member into aggregate data use.
Future<bool> resolveVillagePromiseAcceptance({
  required Future<bool> Function() readLocal,
  required Future<Map<String, dynamic>?> Function() readReceipt,
  required Future<void> Function() cacheAccepted,
}) async {
  try {
    if (await readLocal()) return true;
  } on Object {
    // Browser storage may be unavailable or cleared.
  }

  // A failed server read is not evidence that onboarding is incomplete.
  final receipt = await readReceipt();
  final accepted = receipt != null &&
      receipt['consentVersion'] == 'census-consent-v1' &&
      receipt['allowAggregateUse'] is bool &&
      receipt['updatedAt'] is Timestamp;
  if (accepted) {
    try {
      await cacheAccepted();
    } on Object {
      // The account-level receipt remains the durable source.
    }
  }
  return accepted;
}

class AuthService {
  FirebaseAuth get _auth {
    if (Firebase.apps.isEmpty) {
      throw const AuthSetupException(
        'Sign-in is not connected yet. Run flutterfire configure and enable '
        'the sign-in provider in Firebase.',
      );
    }
    return FirebaseAuth.instance;
  }

  Future<UserCredential> signInWithEmail(
    String email,
    String password,
  ) async {
    final credential = await _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    await ProfileService().ensureCurrentUserProfile();
    await _ensureAnonymousName();
    return credential;
  }

  Future<UserCredential> createAccount({
    required String name,
    required String email,
    required String password,
  }) async {
    final credential = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    recordSiteAnalyticsEvent('sign_up');
    await credential.user?.updateDisplayName(name.trim());
    await ProfileService().ensureCurrentUserProfile(
      preferredUsername: name,
    );
    await _ensureAnonymousName();
    return credential;
  }

  Future<void> sendPasswordReset(String email) {
    return _auth.sendPasswordResetEmail(email: email.trim());
  }

  Future<void> requestUsernamePasswordReset(String username) async {
    await FirebaseFunctions.instanceFor(region: 'us-east1')
        .httpsCallable('requestUsernamePasswordReset')
        .call({'username': username.trim()});
  }

  bool _googleInitialized = false;

  Future<void> signInWithGoogle() async {
    final provider = GoogleAuthProvider()
      ..setCustomParameters({'prompt': 'select_account'});
    if (kIsWeb) {
      // GitHub Pages cannot proxy Firebase's redirect helper. A popup keeps
      // the authentication result in the same app session.
      final credential = await _auth.signInWithPopup(provider);
      if (credential.additionalUserInfo?.isNewUser == true) recordSiteAnalyticsEvent('sign_up');
      await ProfileService().ensureCurrentUserProfile();
      await _ensureAnonymousName();
      return;
    }

    if (!_googleInitialized) {
      await GoogleSignIn.instance.initialize(
        clientId: defaultTargetPlatform == TargetPlatform.iOS
            ? DefaultFirebaseOptions.googleIosClientId
            : null,
        serverClientId: DefaultFirebaseOptions.googleServerClientId,
      );
      _googleInitialized = true;
    }
    final googleUser = await GoogleSignIn.instance.authenticate();
    final googleAuth = googleUser.authentication;
    final credential = GoogleAuthProvider.credential(
      idToken: googleAuth.idToken,
    );
    await _auth.signInWithCredential(credential);
    await ProfileService().ensureCurrentUserProfile();
    await _ensureAnonymousName();
  }

  Future<UserCredential> signInWithApple() async {
    final provider = AppleAuthProvider()
      ..addScope('email')
      ..addScope('name');
    final credential = kIsWeb
        ? await _auth.signInWithPopup(provider)
        : await _auth.signInWithProvider(provider);
    if (credential.additionalUserInfo?.isNewUser == true) recordSiteAnalyticsEvent('sign_up');
    await ProfileService().ensureCurrentUserProfile();
    await _ensureAnonymousName();
    return credential;
  }

  Future<void> _ensureAnonymousName() async {
    try {
      await AnonymousIdentityService.currentName();
    } catch (_) {
      // Retry from the composer if the network is temporarily unavailable.
    }
  }

  User? get currentUser => _auth.currentUser;

  Stream<User?> authStateChanges() => _auth.authStateChanges();

  String _promiseKey(String uid) => 'village_promise_accepted_$uid';

  Future<bool> hasAcceptedVillagePromise() async {
    final user = _auth.currentUser;
    if (user == null) return false;
    final accepted = await resolveVillagePromiseAcceptance(
      readLocal: () async {
        final preferences = await SharedPreferences.getInstance();
        return preferences.getBool(_promiseKey(user.uid)) ?? false;
      },
      readReceipt: () async {
        final snapshot = await FirebaseFirestore.instance
            .collection('village_census_consents').doc(user.uid)
            .get(const GetOptions(source: Source.server));
        return snapshot.data();
      },
      cacheAccepted: () async {
        final preferences = await SharedPreferences.getInstance();
        await preferences.setBool(_promiseKey(user.uid), true);
      },
    );
    if (_auth.currentUser?.uid != user.uid) {
      throw const AuthSetupException('Your account changed. Please sign in again.');
    }
    return accepted;
  }

  Future<void> saveCensusConsent(bool consent) async {
    final user = _auth.currentUser;
    if (user == null) throw const AuthSetupException('Please sign in first.');
    await FirebaseFirestore.instance.collection('village_census_consents').doc(user.uid).set({
      'allowAggregateUse': consent,
      'consentVersion': 'census-consent-v1',
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> acceptVillagePromise() async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const AuthSetupException('Please sign in before accepting the promise.');
    }
    // The promise screen already saved the durable account receipt before
    // calling this method; caching locally should not block completed onboarding.
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setBool(_promiseKey(user.uid), true);
    } on Object {
      // Future sign-ins recover acceptance from the private receipt.
    }
  }

  Future<void> signOut() async {
    await NotificationService.stopListening();
    ProfileService.usernameNotifier.value = null;
    await _auth.signOut();
  }

  Future<void> reauthenticateForAccountDeletion({String? password}) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const AuthSetupException('Please sign in again to delete your account.');
    }

    final providers = user.providerData.map((info) => info.providerId).toSet();
    if (providers.contains('password')) {
      final email = user.email;
      if (email == null || email.isEmpty || password == null || password.isEmpty) {
        throw const AuthSetupException('Enter your password to verify your account.');
      }
      await user.reauthenticateWithCredential(
        EmailAuthProvider.credential(email: email, password: password),
      );
      return;
    }

    final provider = providers.contains('google.com')
        ? GoogleAuthProvider()
        : providers.contains('apple.com')
            ? AppleAuthProvider()
            : null;
    if (provider == null) {
      throw const AuthSetupException(
        'Sign out and sign back in with your usual sign-in method, then try again.',
      );
    }

    if (kIsWeb) {
      await user.reauthenticateWithPopup(provider);
      return;
    }

    if (provider is GoogleAuthProvider) {
      if (!_googleInitialized) {
        await GoogleSignIn.instance.initialize(
          clientId: defaultTargetPlatform == TargetPlatform.iOS
              ? DefaultFirebaseOptions.googleIosClientId
              : null,
          serverClientId: DefaultFirebaseOptions.googleServerClientId,
        );
        _googleInitialized = true;
      }
      final googleUser = await GoogleSignIn.instance.authenticate();
      final googleAuth = googleUser.authentication;
      await user.reauthenticateWithCredential(
        GoogleAuthProvider.credential(idToken: googleAuth.idToken),
      );
      return;
    }

    await user.reauthenticateWithProvider(provider);
  }

  static bool isSignInCanceled(Object error) {
    if (error is FirebaseAuthException) {
      return error.code == 'popup-closed-by-user' ||
          error.code == 'cancelled-popup-request' ||
          error.code == 'canceled-popup-request';
    }
    return error is GoogleSignInException &&
        error.code == GoogleSignInExceptionCode.canceled;
  }

  static String messageFor(Object error) {
    if (error is AuthSetupException) return error.message;
    if (error is FirebaseAuthException) {
      return switch (error.code) {
        'invalid-email' => 'Enter a valid email address.',
        'invalid-credential' || 'wrong-password' || 'user-not-found' =>
          'That email or password is incorrect.',
        'email-already-in-use' =>
          'An account already exists for that email. Try signing in.',
        'weak-password' => 'Use a stronger password with at least 6 characters.',
        'too-many-requests' =>
          'Too many attempts. Please wait a moment and try again.',
        'popup-closed-by-user' || 'canceled-popup-request' =>
          'Sign-in was canceled.',
        'unauthorized-domain' =>
            'This website must be added to Firebase Authorized domains.',
        'operation-not-allowed' =>
            'This sign-in option must be enabled in Firebase Authentication.',
        'network-request-failed' =>
            'Firebase could not connect. Check your internet connection and try again.',
        'account-exists-with-different-credential' =>
          'That email already uses a different sign-in method.',
        _ => error.message ?? 'We could not sign you in. Please try again.',
      };
    }
    return 'Sign-in error: $error';
  }
}

class AuthSetupException implements Exception {
  const AuthSetupException(this.message);
  final String message;
}
