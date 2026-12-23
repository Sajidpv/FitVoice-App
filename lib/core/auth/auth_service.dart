import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:injectable/injectable.dart';

/// Minimal user identity the app needs (kept Firebase-free so callers and
/// tests don't depend on the SDK).
class AuthUser {
  const AuthUser({
    required this.uid,
    required this.isAnonymous,
    this.email,
  });

  final String uid;
  final bool isAnonymous;
  final String? email;
}

/// Auth seam (TDD §4 / flows §1). The app signs in anonymously at first launch
/// so sync has a uid immediately; on sign-up the anonymous account is *linked*
/// to an email credential, which keeps the same uid — so all locally-created
/// data stays owned by the user with no remapping.
abstract class AuthService {
  Stream<AuthUser?> get changes;
  AuthUser? get current;

  /// Returns the current user, signing in anonymously if there is none.
  Future<AuthUser> ensureSignedIn();

  /// Upgrades the current (anonymous) account to a permanent email/password
  /// account, preserving the uid. Throws [AuthLinkException] on conflicts.
  Future<AuthUser> linkEmailPassword({
    required String email,
    required String password,
  });

  Future<void> signOut();
}

/// Raised when linking can't proceed (e.g. the email already belongs to
/// another account, which would require a sign-in + data-merge flow that is
/// out of scope here).
class AuthLinkException implements Exception {
  const AuthLinkException(this.code, this.message);
  final String code;
  final String message;

  @override
  String toString() => 'AuthLinkException($code): $message';
}

@LazySingleton(as: AuthService)
class FirebaseAuthService implements AuthService {
  FirebaseAuthService();

  FirebaseAuth get _auth => FirebaseAuth.instance;

  AuthUser? _map(User? u) => u == null
      ? null
      : AuthUser(uid: u.uid, isAnonymous: u.isAnonymous, email: u.email);

  @override
  Stream<AuthUser?> get changes => _auth.authStateChanges().map(_map);

  @override
  // Null rather than an error when the app runs without Firebase.
  AuthUser? get current =>
      Firebase.apps.isEmpty ? null : _map(_auth.currentUser);

  @override
  Future<AuthUser> ensureSignedIn() async {
    final existing = _auth.currentUser;
    if (existing != null) return _map(existing)!;
    final credential = await _auth.signInAnonymously();
    return _map(credential.user)!;
  }

  @override
  Future<AuthUser> linkEmailPassword({
    required String email,
    required String password,
  }) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const AuthLinkException(
          'no-current-user', 'Sign in before linking an account.');
    }
    try {
      final credential =
          EmailAuthProvider.credential(email: email, password: password);
      final result = await user.linkWithCredential(credential);
      return _map(result.user)!;
    } on FirebaseAuthException catch (e) {
      throw AuthLinkException(e.code, e.message ?? 'Could not link account.');
    }
  }

  @override
  Future<void> signOut() => _auth.signOut();
}
