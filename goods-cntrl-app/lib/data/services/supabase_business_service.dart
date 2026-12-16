import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/errors/failures.dart';
import '../../domain/enums/app_enums.dart';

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

  /// For Manufacturer: fetch distributor connections (including PENDING for approval).
  Future<List<Map<String, dynamic>>> fetchDistributorConnectionsForManufacturer(
    String manufacturerBusinessId,
  ) async {
    try {
      final res = await _client
          .from('manufacturer_distributors')
          .select('*, distributor:businesses!manufacturer_distributors_distributor_business_id_fkey(*)')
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

  /// For Manufacturer Owner: update KYC policy for connected Distributors & Carpenters.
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

  /// For Manufacturer: server-side filtered & paginated Network members RPC.
  Future<List<Map<String, dynamic>>> fetchManufacturerNetworkMembers({
    required String manufacturerBusinessId,
    required bool includeDistributors,
    required bool includeCarpenters,
    String? searchQuery,
    int page = 0,
    int pageSize = 20,
  }) async {
    try {
      final res = await _client.rpc(
        'get_manufacturer_network_members',
        params: {
          'p_manufacturer_business_id': manufacturerBusinessId,
          'p_include_distributors': includeDistributors,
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

  /// For Manufacturer (or self): update profile details.
  Future<void> updateUserProfile({
    required String userId,
    required String firstName,
    required String lastName,
    required String mobile,
    required String address,
    required String pincode,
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
      if (updatePhoto) {
        payload['photo_url'] = photoUrl;
      }
      await _client.from('profiles').update(payload).eq('id', userId);
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  /// For Distributor: fetch connected Manufacturers.
  Future<List<Map<String, dynamic>>> fetchManufacturerConnectionsForDistributor(
    String distributorBusinessId,
  ) async {
    try {
      final res = await _client
          .from('manufacturer_distributors')
          .select('*, manufacturer:businesses!manufacturer_distributors_manufacturer_business_id_fkey(*)')
          .eq('distributor_business_id', distributorBusinessId)
          .order('created_at', ascending: false);
      return List<Map<String, dynamic>>.from(res);
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  /// For Distributor: fetch all invited Carpenters (selectable when placing order on behalf).
  Future<List<Map<String, dynamic>>> fetchInvitedCarpentersForDistributor(
    String distributorBusinessId,
  ) async {
    try {
      final res = await _client
          .from('distributor_carpenters')
          .select('carpenter:profiles!distributor_carpenters_carpenter_user_id_fkey(*)')
          .eq('distributor_business_id', distributorBusinessId)
          .eq('status', 'ACTIVE');
      return List<Map<String, dynamic>>.from(res)
          .map((row) => row['carpenter'] as Map<String, dynamic>)
          .toList();
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  /// For Distributor: server-side search of invited Carpenters (scalable for 100s+ carpenters).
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

  /// For Distributor directory: strictly Carpenters who have placed >= 1 order (paginated).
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

  /// For Carpenter: fetch connected Distributors and their active Manufacturers.
  Future<List<Map<String, dynamic>>> fetchConnectedDistributorsForCarpenter(
    String carpenterUserId,
  ) async {
    try {
      final res = await _client
          .from('distributor_carpenters')
          .select('distributor:businesses!distributor_carpenters_distributor_business_id_fkey(*)')
          .eq('carpenter_user_id', carpenterUserId)
          .eq('status', 'ACTIVE');
      return List<Map<String, dynamic>>.from(res)
          .map((row) => row['distributor'] as Map<String, dynamic>)
          .toList();
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  /// For Carpenter: fetch distinct active Manufacturer IDs connected via given Distributor IDs.
  Future<Set<String>> fetchActiveManufacturerIdsForDistributors(
    List<String> distributorBusinessIds,
  ) async {
    if (distributorBusinessIds.isEmpty) return const {};
    try {
      final res = await _client
          .from('manufacturer_distributors')
          .select('manufacturer_business_id')
          .inFilter('distributor_business_id', distributorBusinessIds)
          .eq('status', 'ACTIVE');
      return List<Map<String, dynamic>>.from(res)
          .map((row) => row['manufacturer_business_id'] as String)
          .toSet();
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }
}
