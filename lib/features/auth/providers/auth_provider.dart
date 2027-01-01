import '../../../services/fcm_service.dart';
import '../../../services/preferences_service.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../../../core/providers/firebase_provider.dart';

final _mockAuthStreamController = StreamController<User?>.broadcast();
User? _mockCurrentUser;

class MockUser implements User {
  @override
  final String? displayName;
  @override
  final String? email;
  @override
  final String? photoURL;
  @override
  final String uid;
  @override
  bool get emailVerified => false;

  MockUser({
    this.displayName = 'Debug Student',
    this.email = 'student@example.com',
    this.photoURL,
    this.uid = 'debug_uid_123',
  });

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class MockUserCredential implements UserCredential {
  @override
  final User user;

  MockUserCredential(this.user);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// Provides the global instance of FirebaseAuth
final firebaseAuthProvider = Provider<FirebaseAuth>((ref) {
  if (!kIsWeb && Platform.isWindows) {
    throw UnsupportedError(
      'FirebaseAuth is not supported on Windows. Use authProvider instead.',
    );
  }
  if (Firebase.apps.isEmpty) {
    throw StateError('Firebase is unavailable; the app is offline.');
  }
  return FirebaseAuth.instance;
});

// A stream provider that emits the current user whenever the auth state changes
final authStateProvider = StreamProvider<User?>((ref) async* {
  if (!kIsWeb && Platform.isWindows) {
    final controller = StreamController<User?>();
    controller.add(_mockCurrentUser);
    final sub = _mockAuthStreamController.stream.listen(
      (u) => controller.add(u),
    );
    ref.onDispose(() {
      sub.cancel();
      controller.close();
    });
    yield* controller.stream;
    return;
  }

  // Wait for Firebase to initialize before reading auth state
  await ref.watch(firebaseInitProvider.future);
  if (Firebase.apps.isEmpty) {
    // Firebase failed to initialize: open offline with the last local
    // session's data instead of trapping the user on a login screen
    // that cannot work. No session means no local account data.
    final owner = PreferencesService.instance.prefs.getString('session_uid');
    yield owner == null
        ? null
        : MockUser(displayName: 'Offline', email: null, uid: owner);
    return;
  }
  yield* ref.watch(firebaseAuthProvider).authStateChanges().map((user) {
    // Read the session owner at event time, not once at provider build:
    // a stale captured owner silently swallowed a legitimate sign-in
    // (the where-filter dropped it and the router never refreshed).
    // A mismatched user is reported as signed out until the session
    // switch publishes them, instead of vanishing entirely.
    final owner = PreferencesService.instance.prefs.getString('session_uid');
    return sessionVisibleUid(user?.uid, owner) ? user : null;
  });
});

/// Whether [uid] may be exposed as the signed-in user for the session
/// owned by [sessionOwner]. Pure so the swallow regression is testable.
bool sessionVisibleUid(String? uid, String? sessionOwner) =>
    uid != null && uid == sessionOwner;

// Provider to handle authentication logic
final authProvider = Provider<AuthService>((ref) {
  final auth = ((!kIsWeb && Platform.isWindows) || Firebase.apps.isEmpty)
      ? null
      : ref.watch(firebaseAuthProvider);
  return AuthService(auth, ref.read(fcmServiceProvider));
});

class AuthService {
  final FirebaseAuth? _auth;

  final FCMService? _fcm;
  AuthService(this._auth, this._fcm);

  Future<UserCredential> signInWithEmailPassword(
    String email,
    String password,
  ) async {
    if (!kIsWeb && Platform.isWindows) {
      if (!kDebugMode) throw UnsupportedError('Windows sign-in is unavailable');
      _mockCurrentUser = MockUser(
        displayName: email.split('@')[0],
        email: email,
      );
      _mockAuthStreamController.add(_mockCurrentUser);
      return MockUserCredential(_mockCurrentUser!);
    }
    if (_auth == null) {
      throw StateError('Sign-in is unavailable while Firebase is offline.');
    }
    return await _auth.signInWithEmailAndPassword(
      email: email,
      password: password,
    );
  }

  Future<UserCredential> signUpWithEmailPassword(
    String email,
    String password,
  ) async {
    if (!kIsWeb && Platform.isWindows) {
      if (!kDebugMode) throw UnsupportedError('Windows sign-in is unavailable');
      _mockCurrentUser = MockUser(
        displayName: email.split('@')[0],
        email: email,
      );
      _mockAuthStreamController.add(_mockCurrentUser);
      return MockUserCredential(_mockCurrentUser!);
    }
    if (_auth == null) {
      throw StateError('Sign-up is unavailable while Firebase is offline.');
    }
    return await _auth.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );
  }

  Future<void> signOut() async {
    if (!kIsWeb && Platform.isWindows) {
      _mockCurrentUser = null;
      _mockAuthStreamController.add(null);
      return;
    }

    try {
      await _fcm?.unlink();
    } catch (_) {
      // Best-effort cleanup must never block sign-out.
    }
    // Sign out and disconnect from Google to force account selection next time
    try {
      await GoogleSignIn().signOut();
      await GoogleSignIn().disconnect();
    } catch (e) {
      // Ignore disconnect errors (e.g. if not signed in via Google)
    }

    // Offline there is no Firebase session to end; local data stays.
    await _auth?.signOut();
  }

  Future<UserCredential?> signInWithGoogle() async {
    if (!kIsWeb && Platform.isWindows) {
      if (!kDebugMode) throw UnsupportedError('Windows sign-in is unavailable');
      _mockCurrentUser = MockUser(
        displayName: 'Google Student',
        email: 'google@example.com',
      );
      _mockAuthStreamController.add(_mockCurrentUser);
      return MockUserCredential(_mockCurrentUser!);
    }
    // Trigger the authentication flow
    final GoogleSignInAccount? googleUser = await GoogleSignIn().signIn();

    if (googleUser == null) {
      return null; // The user canceled the sign-in
    }

    // Obtain the auth details from the request
    final GoogleSignInAuthentication googleAuth =
        await googleUser.authentication;

    // Create a new credential
    final OAuthCredential credential = GoogleAuthProvider.credential(
      accessToken: googleAuth.accessToken,
      idToken: googleAuth.idToken,
    );

    if (_auth == null) {
      throw StateError('Sign-in is unavailable while Firebase is offline.');
    }
    // Once signed in, return the UserCredential
    return await _auth.signInWithCredential(credential);
  }

  User? get currentUser => _auth?.currentUser;

  bool get usesPasswordProvider =>
      currentUser?.providerData.any((p) => p.providerId == 'password') ?? false;

  /// Re-authenticates so destructive actions get a fresh auth_time claim.
  /// Returns false when the user cancels the Google flow.
  Future<bool> reauthenticate({String? password}) async {
    final user = currentUser;
    if (user == null) return false;
    if (usesPasswordProvider) {
      if (password == null || password.isEmpty || user.email == null) {
        return false;
      }
      await user.reauthenticateWithCredential(
        EmailAuthProvider.credential(email: user.email!, password: password),
      );
    } else {
      final googleUser = await GoogleSignIn().signIn();
      if (googleUser == null) return false;
      final googleAuth = await googleUser.authentication;
      await user.reauthenticateWithCredential(
        GoogleAuthProvider.credential(
          accessToken: googleAuth.accessToken,
          idToken: googleAuth.idToken,
        ),
      );
    }
    await user.getIdToken(true);
    return true;
  }

  Future<String?> freshIdToken() async {
    final user = currentUser;
    if (user == null) return null;
    return user.getIdToken(true);
  }
}

/// Authorized administrator emails for role-based access control.
///
/// Server-side enforcement in `firestore.rules` requires either the Firebase
/// Auth custom claim `admin == true` OR a verified ID token whose email is in
/// this set. Unverified accounts and other emails are always denied.
const Set<String> kAuthorizedAdminEmails = {'lalitjindal519@gmail.com'};

/// Returns true if [email] is verified and listed in [kAuthorizedAdminEmails].
bool isAuthorizedAdminEmail(String? email, {required bool emailVerified}) {
  if (!emailVerified || email == null) return false;
  return kAuthorizedAdminEmails.contains(email.trim().toLowerCase());
}

/// Pure helper evaluating whether Firebase ID token [claims] grant admin access.
bool hasAdminClaims(Map<String, dynamic>? claims) {
  if (claims == null) return false;
  if (claims['admin'] == true) return true;
  final tokenEmail = claims['email'];
  final emailVerified = claims['email_verified'] == true;
  return tokenEmail is String &&
      isAuthorizedAdminEmail(tokenEmail, emailVerified: emailVerified);
}

final adminAccessProvider = FutureProvider<bool>((ref) async {
  final user = ref.watch(authStateProvider).valueOrNull;
  if (user == null ||
      (!kIsWeb && Platform.isWindows) ||
      Firebase.apps.isEmpty) {
    return false;
  }
  final token = await user.getIdTokenResult();
  return hasAdminClaims(token.claims);
});
