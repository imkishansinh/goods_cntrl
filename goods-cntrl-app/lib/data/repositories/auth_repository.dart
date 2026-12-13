import 'dart:typed_data';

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

  Future<String> uploadProfilePhoto({
    required Uint8List bytes,
    required String fileExtension,
  }) =>
      _service.uploadProfilePhoto(bytes: bytes, fileExtension: fileExtension);

  Future<void> updateMyProfilePhoto(String? photoUrl) =>
      _service.updateMyProfilePhoto(photoUrl);

  Future<String> completeManufacturerOnboarding({
    required String firstName,
    required String lastName,
    required GenderType gender,
    required String mobile,
    required String address,
    required String pincode,
    required String businessName,
    required String businessAddress,
    required String businessPincode,
    String? nickName,
    String? photoUrl,
  }) =>
      _service.completeManufacturerOnboarding(
        firstName: firstName,
        lastName: lastName,
        gender: gender,
        mobile: mobile,
        address: address,
        pincode: pincode,
        businessName: businessName,
        businessAddress: businessAddress,
        businessPincode: businessPincode,
        nickName: nickName,
        photoUrl: photoUrl,
      );

  Future<String> completeDistributorOnboarding({
    required String inviteCode,
    required String firstName,
    required String lastName,
    required GenderType gender,
    required String mobile,
    required String address,
    required String pincode,
    required String businessName,
    required String businessAddress,
    required String businessPincode,
    String? nickName,
    String? photoUrl,
  }) =>
      _service.completeDistributorOnboarding(
        inviteCode: inviteCode,
        firstName: firstName,
        lastName: lastName,
        gender: gender,
        mobile: mobile,
        address: address,
        pincode: pincode,
        businessName: businessName,
        businessAddress: businessAddress,
        businessPincode: businessPincode,
        nickName: nickName,
        photoUrl: photoUrl,
      );

  Future<String> completeCarpenterOnboarding({
    required String inviteCode,
    required String firstName,
    required String lastName,
    required GenderType gender,
    required String mobile,
    required String address,
    required String pincode,
    String? nickName,
    String? photoUrl,
  }) =>
      _service.completeCarpenterOnboarding(
        inviteCode: inviteCode,
        firstName: firstName,
        lastName: lastName,
        gender: gender,
        mobile: mobile,
        address: address,
        pincode: pincode,
        nickName: nickName,
        photoUrl: photoUrl,
      );
}
