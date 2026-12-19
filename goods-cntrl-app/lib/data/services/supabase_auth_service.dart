import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/errors/failures.dart';
import '../../domain/enums/app_enums.dart';
import '../../domain/models/user_profile.dart';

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
        emailRedirectTo: 'goodscntrl://login-callback',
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

  Future<String> uploadProfilePhoto({
    required Uint8List bytes,
    required String fileExtension,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const AppFailure('Not authenticated');
    }
    final ext = (fileExtension == 'png' || fileExtension == 'webp')
        ? fileExtension
        : 'jpg';
    final mime = switch (ext) {
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => 'image/jpeg',
    };
    final path = '$userId/avatar.$ext';
    try {
      await _client.storage.from('profile-photos').uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(
              contentType: mime,
              upsert: true,
              cacheControl: '3600',
            ),
          );
      final publicUrl =
          _client.storage.from('profile-photos').getPublicUrl(path);
      final version = DateTime.now().millisecondsSinceEpoch;
      return '$publicUrl?v=$version';
    } on StorageException catch (e) {
      throw AppFailure(e.message);
    } catch (e) {
      throw AppFailure('Failed to upload profile photo: $e');
    }
  }

  /// Uploads a visiting card image (`front` or `back`) to private `business-cards`
  /// storage and returns its storage object path.
  Future<String> uploadVisitingCardPhoto({
    required Uint8List bytes,
    required String fileExtension,
    required bool isFront,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const AppFailure('Not authenticated');
    }
    final ext = (fileExtension == 'png' || fileExtension == 'webp')
        ? fileExtension
        : 'jpg';
    final mime = switch (ext) {
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => 'image/jpeg',
    };
    final side = isFront ? 'front' : 'back';
    final ts = DateTime.now().millisecondsSinceEpoch;
    final path = '$userId/visiting_${side}_$ts.$ext';
    try {
      await _client.storage.from('business-cards').uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(
              contentType: mime,
              upsert: true,
              cacheControl: '3600',
            ),
          );
      return path;
    } on StorageException catch (e) {
      throw AppFailure(e.message);
    } catch (e) {
      throw AppFailure('Failed to upload visiting card photo: $e');
    }
  }

  Future<String?> createVisitingCardSignedUrl(String storagePath) async {
    if (storagePath.trim().isEmpty) return null;
    try {
      return await _client.storage
          .from('business-cards')
          .createSignedUrl(storagePath, 3600);
    } catch (_) {
      return null;
    }
  }

  Future<void> updateMyProfilePhoto(String? photoUrl) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const AppFailure('Not authenticated');
    }
    try {
      await _client
          .from('profiles')
          .update({'photo_url': photoUrl})
          .eq('id', userId);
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
    required String pincode,
    required DateTime birthDate,
    required String businessName,
    required String businessAddress,
    required String businessPincode,
    required String businessShortCode,
    required String gstNumber,
    required double latitude,
    required double longitude,
    required String visitingCardFrontPath,
    required String visitingCardBackPath,
    DateTime? anniversaryDate,
    String? nickName,
    String? photoUrl,
  }) async {
    try {
      final res = await _client.rpc(
        'complete_manufacturer_onboarding_v2',
        params: {
          'p_first_name': firstName,
          'p_last_name': lastName,
          'p_gender': gender.dbValue,
          'p_mobile': mobile,
          'p_address': address,
          'p_pincode': pincode,
          'p_birth_date': UserProfile.formatIsoDate(birthDate),
          'p_business_name': businessName,
          'p_business_address': businessAddress,
          'p_business_pincode': businessPincode,
          'p_business_short_code': businessShortCode.trim().toUpperCase(),
          'p_gst_number': gstNumber.trim().toUpperCase(),
          'p_latitude': latitude,
          'p_longitude': longitude,
          'p_visiting_card_front_path': visitingCardFrontPath,
          'p_visiting_card_back_path': visitingCardBackPath,
          'p_anniversary_date': anniversaryDate != null
              ? UserProfile.formatIsoDate(anniversaryDate)
              : null,
          'p_nick_name': nickName,
          'p_photo_url': photoUrl,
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
    required String pincode,
    required DateTime birthDate,
    required String businessName,
    required String businessAddress,
    required String businessPincode,
    required String businessShortCode,
    required String gstNumber,
    required double latitude,
    required double longitude,
    required String visitingCardFrontPath,
    required String visitingCardBackPath,
    DateTime? anniversaryDate,
    String? nickName,
    String? photoUrl,
  }) async {
    try {
      final res = await _client.rpc(
        'complete_distributor_onboarding_v2',
        params: {
          'p_invite_code': inviteCode,
          'p_first_name': firstName,
          'p_last_name': lastName,
          'p_gender': gender.dbValue,
          'p_mobile': mobile,
          'p_address': address,
          'p_pincode': pincode,
          'p_birth_date': UserProfile.formatIsoDate(birthDate),
          'p_business_name': businessName,
          'p_business_address': businessAddress,
          'p_business_pincode': businessPincode,
          'p_business_short_code': businessShortCode.trim().toUpperCase(),
          'p_gst_number': gstNumber.trim().toUpperCase(),
          'p_latitude': latitude,
          'p_longitude': longitude,
          'p_visiting_card_front_path': visitingCardFrontPath,
          'p_visiting_card_back_path': visitingCardBackPath,
          'p_anniversary_date': anniversaryDate != null
              ? UserProfile.formatIsoDate(anniversaryDate)
              : null,
          'p_nick_name': nickName,
          'p_photo_url': photoUrl,
        },
      );
      return res as String;
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  Future<String> completeDealerOnboarding({
    required String inviteCode,
    required String firstName,
    required String lastName,
    required GenderType gender,
    required String mobile,
    required String address,
    required String pincode,
    required DateTime birthDate,
    required String businessName,
    required String businessAddress,
    required String businessPincode,
    required String businessShortCode,
    required String gstNumber,
    required double latitude,
    required double longitude,
    required String visitingCardFrontPath,
    required String visitingCardBackPath,
    DateTime? anniversaryDate,
    String? nickName,
    String? photoUrl,
  }) async {
    try {
      final res = await _client.rpc(
        'complete_dealer_onboarding',
        params: {
          'p_invite_code': inviteCode,
          'p_first_name': firstName,
          'p_last_name': lastName,
          'p_gender': gender.dbValue,
          'p_mobile': mobile,
          'p_address': address,
          'p_pincode': pincode,
          'p_birth_date': UserProfile.formatIsoDate(birthDate),
          'p_business_name': businessName,
          'p_business_address': businessAddress,
          'p_business_pincode': businessPincode,
          'p_business_short_code': businessShortCode.trim().toUpperCase(),
          'p_gst_number': gstNumber.trim().toUpperCase(),
          'p_latitude': latitude,
          'p_longitude': longitude,
          'p_visiting_card_front_path': visitingCardFrontPath,
          'p_visiting_card_back_path': visitingCardBackPath,
          'p_anniversary_date': anniversaryDate != null
              ? UserProfile.formatIsoDate(anniversaryDate)
              : null,
          'p_nick_name': nickName,
          'p_photo_url': photoUrl,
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
    required String pincode,
    required DateTime birthDate,
    DateTime? anniversaryDate,
    String? nickName,
    String? photoUrl,
  }) async {
    try {
      final res = await _client.rpc(
        'complete_carpenter_onboarding_v2',
        params: {
          'p_invite_code': inviteCode,
          'p_first_name': firstName,
          'p_last_name': lastName,
          'p_gender': gender.dbValue,
          'p_mobile': mobile,
          'p_address': address,
          'p_pincode': pincode,
          'p_birth_date': UserProfile.formatIsoDate(birthDate),
          'p_anniversary_date': anniversaryDate != null
              ? UserProfile.formatIsoDate(anniversaryDate)
              : null,
          'p_nick_name': nickName,
          'p_photo_url': photoUrl,
        },
      );
      return res as String;
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }
}
