import 'package:flutter/foundation.dart';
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
  }) async {
    final response = await _client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
    // Challenge assignment is idempotent and must not fail login itself.
    try {
      await _client.rpc<dynamic>('ensure_player_challenges');
    } catch (error) {
      debugPrint('MIND ORBIT challenge assignment will retry later: $error');
    }
    return response;
  }

  Future<void> requestPasswordRecovery(String email) {
    final redirectTo = kIsWeb
        ? Uri.base.resolve('/reset-password').toString()
        : 'mindorbit://reset-password';
    return _client.auth.resetPasswordForEmail(
      email.trim(),
      redirectTo: redirectTo,
    );
  }

  Future<void> signOut() => _client.auth.signOut();

  User? get currentUser =>
      AppBootstrap.isSupabaseInitialized
          ? Supabase.instance.client.auth.currentUser
          : null;
}
