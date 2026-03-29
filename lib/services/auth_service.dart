import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Service class responsible for managing user authentication via Firebase.
/// 
/// This class handles login, registration, and logout processes, and provides
/// a stream-like behavior via `ChangeNotifier` to update the UI when the
/// authentication state changes.
class AuthService extends ChangeNotifier {
  final FirebaseAuth _auth = FirebaseAuth.instance;

  /// Returns the currently logged-in Firebase user, or null if unauthenticated.
  User? get currentUser => _auth.currentUser;

  /// Attempts to sign in a user with an email and password.
  /// 
  /// Returns `null` on success, or an error message string on failure.
  Future<String?> login(String email, String password) async {
    try {
      await _auth.signInWithEmailAndPassword(email: email, password: password);
      notifyListeners();
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  /// Registers a new user account with Firebase and sets their display name.
  /// 
  /// Returns `null` on success, or an error message string on failure.
  Future<String?> register(String email, String password, String name) async {
    try {
      UserCredential cred = await _auth.createUserWithEmailAndPassword(email: email, password: password);
      // Update the user's profile with the provided nickname/name.
      await cred.user?.updateDisplayName(name);
      notifyListeners();
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  /// Signs out the current user and clears the authentication session.
  Future<void> logout() async {
    await _auth.signOut();
    notifyListeners();
  }
}

