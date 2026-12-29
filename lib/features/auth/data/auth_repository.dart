import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/profile.dart';

abstract interface class AuthRepository {
  String? get userId;
  Stream<AuthChangeEvent> get changes;
  Future<void> signIn(String email, String password);
  Future<void> signOut();
  Future<Profile?> profile(String id);
  Future<Profile> saveProfile(String id, String name, String? phone);
  Future<void> changePassword(String currentPassword, String password);
}

class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this.client);

  final SupabaseClient client;
  static const _fields = 'id, full_name, email, role, is_active, phone';

  @override
  String? get userId => client.auth.currentSession?.user.id;

  @override
  Stream<AuthChangeEvent> get changes =>
      client.auth.onAuthStateChange.map((state) => state.event);

  @override
  Future<void> signIn(String email, String password) async {
    await client.auth.signInWithPassword(email: email, password: password);
  }

  @override
  Future<void> signOut() => client.auth.signOut(scope: SignOutScope.local);

  @override
  Future<Profile?> profile(String id) async {
    final row = await client
        .from('profiles')
        .select(_fields)
        .eq('id', id)
        .maybeSingle();
    return row == null ? null : Profile.fromJson(row);
  }

  @override
  Future<Profile> saveProfile(String id, String name, String? phone) async {
    final row = await client
        .from('profiles')
        .update({'full_name': name, 'phone': phone})
        .eq('id', id)
        .select(_fields)
        .single();
    return Profile.fromJson(row);
  }

  @override
  Future<void> changePassword(String currentPassword, String password) async {
    await client.auth.updateUser(
      UserAttributes(password: password, currentPassword: currentPassword),
    );
  }
}
