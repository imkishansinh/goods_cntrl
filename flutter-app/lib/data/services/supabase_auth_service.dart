import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/errors/failures.dart';
import '../../domain/enums/app_enums.dart';

class SupabaseAuthService {
  SupabaseAuthService(this._client);

  final SupabaseClient _client;

  Stream<AuthState> get onAuthStateChange => _client.auth.onAuthStateChange;

  User? get currentUser => _client.auth.currentUser;

  Future<AuthResponse> signInWithEmail({
    required String email,
    required String password,
  }) async {
    try {
      return await _client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
    } on AuthException catch (e) {
      throw AppFailure(e.message, code: e.statusCode);
    } catch (e) {
      throw AppFailure('Sign in failed: $e');
    }
  }

  Future<AuthResponse> signUpWithEmail({
    required String email,
    required String password,
  }) async {
    try {
      return await _client.auth.signUp(
        email: email.trim(),
        password: password,
        emailRedirectTo: 'goodsctrl://login-callback',
      );
    } on AuthException catch (e) {
      throw AppFailure(e.message, code: e.statusCode);
    } catch (e) {
      throw AppFailure('Sign up failed: $e');
    }
  }

  Future<void> signOut() async {
    await _client.auth.signOut();
  }

  Future<Map<String, dynamic>?> fetchProfile(String userId) async {
    try {
      return await _client
          .from('profiles')
          .select()
          .eq('id', userId)
          .maybeSingle();
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  Future<List<Map<String, dynamic>>> fetchUserBusinesses(String userId) async {
    try {
      final res = await _client
          .from('user_businesses')
          .select('*, businesses(*)')
          .eq('user_id', userId);
      return List<Map<String, dynamic>>.from(res);
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  Future<String> completeManufacturerOnboarding({
    required String firstName,
    required String lastName,
    required GenderType gender,
    required String mobile,
    required String address,
    required String businessName,
    required String businessAddress,
    String? nickName,
  }) async {
    try {
      final res = await _client.rpc(
        'complete_manufacturer_onboarding',
        params: {
          'p_first_name': firstName,
          'p_last_name': lastName,
          'p_gender': gender.dbValue,
          'p_mobile': mobile,
          'p_address': address,
          'p_business_name': businessName,
          'p_business_address': businessAddress,
          'p_nick_name': nickName,
        },
      );
      return res as String;
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  Future<String> completeDistributorOnboarding({
    required String inviteCode,
    required String firstName,
    required String lastName,
    required GenderType gender,
    required String mobile,
    required String address,
    required String businessName,
    required String businessAddress,
    String? nickName,
  }) async {
    try {
      final res = await _client.rpc(
        'complete_distributor_onboarding',
        params: {
          'p_invite_code': inviteCode,
          'p_first_name': firstName,
          'p_last_name': lastName,
          'p_gender': gender.dbValue,
          'p_mobile': mobile,
          'p_address': address,
          'p_business_name': businessName,
          'p_business_address': businessAddress,
          'p_nick_name': nickName,
        },
      );
      return res as String;
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  Future<String> completeCarpenterOnboarding({
    required String inviteCode,
    required String firstName,
    required String lastName,
    required GenderType gender,
    required String mobile,
    required String address,
    String? nickName,
  }) async {
    try {
      final res = await _client.rpc(
        'complete_carpenter_onboarding',
        params: {
          'p_invite_code': inviteCode,
          'p_first_name': firstName,
          'p_last_name': lastName,
          'p_gender': gender.dbValue,
          'p_mobile': mobile,
          'p_address': address,
          'p_nick_name': nickName,
        },
      );
      return res as String;
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }
}
