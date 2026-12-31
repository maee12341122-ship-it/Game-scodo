import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/bootstrap/app_bootstrap.dart';

class AuthRepository {
  SupabaseClient get _client {
    if (!AppBootstrap.isSupabaseInitialized) {
      throw StateError('Cloud authentication is not configured.');
    }
    return Supabase.instance.client;
  }

  Future<AuthResponse> signUp({
    required String email,
    required String password,
    required String displayName,
  }) {
    return _client.auth.signUp(
      email: email.trim(),
      password: password,
      data: <String, Object?>{
        'display_name': displayName.trim(),
      },
    );
  }

  Future<AuthResponse> signIn({
    required String email,
    required String password,
  }) {
    return _client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
  }

  Future<void> requestPasswordRecovery(String email) {
    return _client.auth.resetPasswordForEmail(email.trim());
  }

  Future<void> signOut() => _client.auth.signOut();

  User? get currentUser =>
      AppBootstrap.isSupabaseInitialized
          ? Supabase.instance.client.auth.currentUser
          : null;
}
