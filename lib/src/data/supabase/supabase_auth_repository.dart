import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/account.dart';
import '../../domain/repositories.dart';
import 'supabase_errors.dart';

class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._client, {required this._redirectUrl});

  final SupabaseClient _client;

  /// Where links in confirmation and reset emails lead.
  final String _redirectUrl;

  GoTrueClient get _auth => _client.auth;

  @override
  AppUser? get currentUser => _toUser(_auth.currentUser);

  @override
  Stream<AppUser?> get userChanges =>
      _auth.onAuthStateChange.map((state) => _toUser(state.session?.user));

  @override
  Stream<void> get passwordRecoveries => _auth.onAuthStateChange.where(
    (state) => state.event == AuthChangeEvent.passwordRecovery,
  );

  @override
  Future<void> ensureSession() => guard(() async {
    if (_auth.currentUser == null) await _auth.signInAnonymously();
  });

  @override
  Future<void> signIn(String email, String password) => guard(
    () => _auth.signInWithPassword(email: email.trim(), password: password),
  );

  @override
  Future<bool> signUp(String name, String email, String password) =>
      guard(() async {
        if (_auth.currentUser?.isAnonymous ?? false) {
          final response = await _auth.updateUser(
            UserAttributes(
              email: email.trim(),
              password: password,
              data: {'display_name': name.trim()},
            ),
            emailRedirectTo: _redirectUrl,
          );
          await _client
              .from('profiles')
              .update({'display_name': name.trim()})
              .eq('id', _auth.currentUser!.id);
          return response.user?.isAnonymous ?? true;
        }
        final response = await _auth.signUp(
          email: email.trim(),
          password: password,
          data: {'display_name': name.trim()},
          emailRedirectTo: _redirectUrl,
        );
        return response.session == null;
      });

  @override
  Future<void> sendPasswordReset(String email) => guard(
    () => _auth.resetPasswordForEmail(email.trim(), redirectTo: _redirectUrl),
  );

  @override
  Future<void> setPassword(String password) =>
      guard(() => _auth.updateUser(UserAttributes(password: password)));

  @override
  Future<void> signOut() => guard(_auth.signOut);

  @override
  Future<void> deleteAccount() => guard(() async {
    await _client.rpc<void>('delete_my_account');
    await _auth.signOut();
  });

  static AppUser? _toUser(User? user) => user == null
      ? null
      : AppUser(id: user.id, email: user.email, isAnonymous: user.isAnonymous);
}
