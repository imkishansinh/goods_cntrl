import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/errors/failures.dart';
import '../../domain/enums/app_enums.dart';
import '../../domain/models/user_profile.dart';

class SupabaseBusinessService {
  SupabaseBusinessService(this._client);

  final SupabaseClient _client;

  Future<Map<String, dynamic>?> validateInviteCode(String code) async {
    try {
      final res = await _client.rpc(
        'validate_invite_code',
        params: {'p_code': code.trim()},
      );
      final list = List<Map<String, dynamic>>.from(res as List);
      return list.isEmpty ? null : list.first;
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  Future<String> connectBusinessByCode(String code) async {
    try {
      final res = await _client.rpc(
        'connect_business_by_code',
        params: {'p_invite_code': code.trim()},
      );
      return res as String;
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  /// For Business Owners (MO, DO, DLO): update business profile metadata.
  Future<Map<String, dynamic>> updateBusinessDetails({
    required String businessId,
    required String businessName,
    required String address,
    required String pincode,
    required String shortCode,
    required String gstNumber,
    double? latitude,
    double? longitude,
    String? visitingCardFrontPath,
    String? visitingCardBackPath,
  }) async {
    try {
      final res = await _client.rpc(
        'update_business_details_v2',
        params: {
          'p_business_id': businessId,
          'p_business_name': businessName.trim(),
          'p_address': address.trim(),
          'p_pincode': pincode.trim(),
          'p_short_code': shortCode.trim().toUpperCase(),
          'p_gst_number': gstNumber.trim().toUpperCase(),
          'p_latitude': latitude,
          'p_longitude': longitude,
          'p_visiting_card_front_path': visitingCardFrontPath,
          'p_visiting_card_back_path': visitingCardBackPath,
        },
      );
      return Map<String, dynamic>.from(res as Map);
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  /// For Manufacturer: fetch distributor connections (including PENDING for approval).
  Future<List<Map<String, dynamic>>> fetchDistributorConnectionsForManufacturer(
    String manufacturerBusinessId,
  ) async {
    try {
      final res = await _client
          .from('manufacturer_distributors')
          .select(
            '*, distributor:businesses!manufacturer_distributors_distributor_business_id_fkey(*)',
          )
          .eq('manufacturer_business_id', manufacturerBusinessId)
          .order('created_at', ascending: false);
      return List<Map<String, dynamic>>.from(res);
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  /// For Manufacturer: approve or block a distributor connection.
  Future<void> updateDistributorConnectionStatus({
    required String connectionId,
    required AccessStatus status,
    required String approvedByUserId,
  }) async {
    try {
      await _client.from('manufacturer_distributors').update({
        'status': status.dbValue,
        'approved_by': approvedByUserId,
      }).eq('id', connectionId);
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  /// For Distributor: approve, reject, or block a dealer connection.
  Future<void> updateDealerConnectionStatus({
    required String connectionId,
    required AccessStatus status,
    required String approvedByUserId,
  }) async {
    try {
      await _client.from('distributor_dealers').update({
        'status': status.dbValue,
        'approved_by': approvedByUserId,
      }).eq('id', connectionId);
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  /// For Dealer: fetch connected Distributors (including PENDING / BLOCKED for AuthBloc gating).
  Future<List<Map<String, dynamic>>> fetchDistributorConnectionsForDealer(
    String dealerBusinessId,
  ) async {
    try {
      final res = await _client
          .from('distributor_dealers')
          .select(
            '*, distributor:businesses!distributor_dealers_distributor_business_id_fkey(*)',
          )
          .eq('dealer_business_id', dealerBusinessId)
          .order('created_at', ascending: false);
      return List<Map<String, dynamic>>.from(res);
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  /// For Distributor: server-side filtered & paginated Dealers directory.
  Future<List<Map<String, dynamic>>> fetchDistributorDealers({
    required String distributorBusinessId,
    String? searchQuery,
    int page = 0,
    int pageSize = 20,
  }) async {
    try {
      final res = await _client.rpc(
        'get_distributor_dealers',
        params: {
          'p_distributor_business_id': distributorBusinessId,
          'p_search': searchQuery,
          'p_limit': pageSize + 1,
          'p_offset': page * pageSize,
        },
      );
      return List<Map<String, dynamic>>.from(res as List);
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  /// For Manufacturer Owner: update KYC policy for connected Distributors, Dealers & Carpenters.
  Future<void> updateBusinessKycPolicy({
    required String businessId,
    required KycPolicy policy,
  }) async {
    try {
      await _client
          .from('businesses')
          .update({'kyc_policy': policy.dbValue})
          .eq('id', businessId);
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  /// Manufacturer Order Offer Discount Configuration
  Future<Map<String, dynamic>> upsertManufacturerOrderOffer({
    required String businessId,
    required bool isEnabled,
    required double minBillAmount,
    required List<Map<String, dynamic>> slabs,
  }) async {
    try {
      final res = await _client.rpc(
        'upsert_manufacturer_order_offer',
        params: {
          'p_business_id': businessId,
          'p_is_enabled': isEnabled,
          'p_min_bill_amount': minBillAmount,
          'p_slabs': slabs,
        },
      );
      return Map<String, dynamic>.from(res as Map);
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  Future<List<Map<String, dynamic>>> fetchManufacturerOrderOffers({
    List<String>? manufacturerIds,
  }) async {
    try {
      final res = await _client.rpc(
        'get_manufacturer_order_offers',
        params: {
          'p_manufacturer_ids': manufacturerIds,
        },
      );
      if (res == null) return const [];
      return List<Map<String, dynamic>>.from(
        (res as List).map((e) => Map<String, dynamic>.from(e as Map)),
      );
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  /// For Manufacturer: server-side filtered & paginated Network members v2 RPC.
  Future<List<Map<String, dynamic>>> fetchManufacturerNetworkMembers({
    required String manufacturerBusinessId,
    required bool includeDistributors,
    required bool includeDealers,
    required bool includeCarpenters,
    String? searchQuery,
    int page = 0,
    int pageSize = 20,
  }) async {
    try {
      final res = await _client.rpc(
        'get_manufacturer_network_members_v2',
        params: {
          'p_manufacturer_business_id': manufacturerBusinessId,
          'p_include_distributors': includeDistributors,
          'p_include_dealers': includeDealers,
          'p_include_carpenters': includeCarpenters,
          'p_search': searchQuery,
          'p_limit': pageSize + 1,
          'p_offset': page * pageSize,
        },
      );
      return List<Map<String, dynamic>>.from(res as List);
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  /// For Manufacturer (or self): upload a member's profile photo to storage.
  Future<String> uploadMemberProfilePhoto({
    required String userId,
    required Uint8List bytes,
    required String fileExtension,
  }) async {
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

  /// For Manufacturer (or self): update profile details including birth & anniversary dates.
  Future<void> updateUserProfile({
    required String userId,
    required String firstName,
    required String lastName,
    required String mobile,
    required String address,
    required String pincode,
    DateTime? birthDate,
    DateTime? anniversaryDate,
    bool updateDates = false,
    String? nickName,
    String? photoUrl,
    bool updatePhoto = false,
  }) async {
    try {
      final payload = <String, dynamic>{
        'first_name': firstName.trim(),
        'last_name': lastName.trim(),
        'nick_name': (nickName != null && nickName.trim().isNotEmpty)
            ? nickName.trim()
            : null,
        'mobile': mobile.trim(),
        'address': address.trim(),
        'pincode': pincode.trim(),
      };
      if (updateDates) {
        if (birthDate != null) {
          payload['birth_date'] = UserProfile.formatIsoDate(birthDate);
        }
        payload['anniversary_date'] = anniversaryDate != null
            ? UserProfile.formatIsoDate(anniversaryDate)
            : null;
      }
      if (updatePhoto) {
        payload['photo_url'] = photoUrl;
      }
      await _client.from('profiles').update(payload).eq('id', userId);
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  /// For Distributor (or Dealer): fetch connected Manufacturers for a Distributor business.
  Future<List<Map<String, dynamic>>> fetchManufacturerConnectionsForDistributor(
    String distributorBusinessId,
  ) async {
    try {
      final res = await _client
          .from('manufacturer_distributors')
          .select(
            '*, manufacturer:businesses!manufacturer_distributors_manufacturer_business_id_fkey(*)',
          )
          .eq('distributor_business_id', distributorBusinessId)
          .order('created_at', ascending: false);
      return List<Map<String, dynamic>>.from(res);
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  /// For Distributor: server-side search of invited Carpenters.
  Future<List<Map<String, dynamic>>> searchInvitedCarpentersForDistributor({
    required String distributorBusinessId,
    String? searchQuery,
    int limit = 20,
  }) async {
    try {
      final res = await _client.rpc(
        'search_distributor_carpenters',
        params: {
          'p_distributor_business_id': distributorBusinessId,
          'p_search': searchQuery,
          'p_limit': limit,
        },
      );
      return List<Map<String, dynamic>>.from(res as List);
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  /// For Dealer: server-side search of invited Carpenters.
  Future<List<Map<String, dynamic>>> searchInvitedCarpentersForDealer({
    required String dealerBusinessId,
    String? searchQuery,
    int limit = 20,
  }) async {
    try {
      final res = await _client.rpc(
        'search_dealer_carpenters',
        params: {
          'p_dealer_business_id': dealerBusinessId,
          'p_search': searchQuery,
          'p_limit': limit,
        },
      );
      return List<Map<String, dynamic>>.from(res as List);
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  /// For Distributor directory: Carpenters who have placed >= 1 order (paginated).
  Future<List<Map<String, dynamic>>> fetchOrderingCarpentersForDistributor(
    String distributorBusinessId, {
    int page = 0,
    int pageSize = 20,
  }) async {
    try {
      final res = await _client.rpc(
        'get_distributor_ordering_carpenters',
        params: {
          'p_distributor_business_id': distributorBusinessId,
          'p_limit': pageSize + 1,
          'p_offset': page * pageSize,
        },
      );
      return List<Map<String, dynamic>>.from(res as List);
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  /// For Dealer directory: Carpenters who have placed >= 1 order via this Dealer (paginated).
  Future<List<Map<String, dynamic>>> fetchOrderingCarpentersForDealer(
    String dealerBusinessId, {
    int page = 0,
    int pageSize = 20,
  }) async {
    try {
      final res = await _client.rpc(
        'get_dealer_ordering_carpenters',
        params: {
          'p_dealer_business_id': dealerBusinessId,
          'p_limit': pageSize + 1,
          'p_offset': page * pageSize,
        },
      );
      return List<Map<String, dynamic>>.from(res as List);
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  /// For Carpenter Order Flow: connected Distributors and Dealers + reachable Manufacturers.
  Future<List<Map<String, dynamic>>> fetchCarpenterOrderPartners() async {
    try {
      final res = await _client.rpc('get_carpenter_order_partners');
      return List<Map<String, dynamic>>.from(res as List);
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }
}
