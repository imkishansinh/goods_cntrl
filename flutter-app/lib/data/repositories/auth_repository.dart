import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/enums/app_enums.dart';
import '../../domain/models/business.dart';
import '../../domain/models/user_profile.dart';
import '../services/supabase_auth_service.dart';

class AuthRepository {
  AuthRepository(this._service);

  final SupabaseAuthService _service;

  Stream<AuthState> get onAuthStateChange => _service.onAuthStateChange;

  User? get currentUser => _service.currentUser;

  Future<AuthResponse> signInWithEmail({
    required String email,
    required String password,
  }) =>
      _service.signInWithEmail(email: email, password: password);

  Future<AuthResponse> signUpWithEmail({
    required String email,
    required String password,
  }) =>
      _service.signUpWithEmail(email: email, password: password);

  Future<void> signOut() => _service.signOut();

  Future<UserProfile?> getProfile(String userId) async {
    final json = await _service.fetchProfile(userId);
    return json == null ? null : UserProfile.fromJson(json);
  }

  Future<List<UserBusiness>> getUserBusinesses(String userId) async {
    final rows = await _service.fetchUserBusinesses(userId);
    return rows.map(UserBusiness.fromJson).toList();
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
  }) =>
      _service.completeManufacturerOnboarding(
        firstName: firstName,
        lastName: lastName,
        gender: gender,
        mobile: mobile,
        address: address,
        businessName: businessName,
        businessAddress: businessAddress,
        nickName: nickName,
      );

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
  }) =>
      _service.completeDistributorOnboarding(
        inviteCode: inviteCode,
        firstName: firstName,
        lastName: lastName,
        gender: gender,
        mobile: mobile,
        address: address,
        businessName: businessName,
        businessAddress: businessAddress,
        nickName: nickName,
      );

  Future<String> completeCarpenterOnboarding({
    required String inviteCode,
    required String firstName,
    required String lastName,
    required GenderType gender,
    required String mobile,
    required String address,
    String? nickName,
  }) =>
      _service.completeCarpenterOnboarding(
        inviteCode: inviteCode,
        firstName: firstName,
        lastName: lastName,
        gender: gender,
        mobile: mobile,
        address: address,
        nickName: nickName,
      );
}
