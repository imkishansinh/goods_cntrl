import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/errors/failures.dart';

class SupabaseRewardService {
  SupabaseRewardService(this._client);

  final SupabaseClient _client;

  Future<Map<String, dynamic>?> getManufacturerRewardConfig(
    String businessId,
  ) async {
    try {
      final res = await _client.rpc(
        'get_manufacturer_reward_config',
        params: {'p_business_id': businessId},
      );
      if (res == null) return null;
      final map = Map<String, dynamic>.from(res as Map);
      if (map['manufacturer_business_id'] == null) return null;
      return map;
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  Future<Map<String, dynamic>> upsertManufacturerRewardConfig({
    required String businessId,
    required bool isEnabled,
    required int minRedeemPoints,
    required int maxRedeemPoints,
    required double rupeesPerPoint,
  }) async {
    try {
      final res = await _client.rpc(
        'upsert_manufacturer_reward_config',
        params: {
          'p_business_id': businessId,
          'p_is_enabled': isEnabled,
          'p_min_redeem_points': minRedeemPoints,
          'p_max_redeem_points': maxRedeemPoints,
          'p_rupees_per_point': rupeesPerPoint,
        },
      );
      return Map<String, dynamic>.from(res as Map);
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  Future<Map<String, dynamic>> generateQrLot({
    required String businessId,
    required String productId,
    required int quantity,
    int? points,
    DateTime? expiresAt,
    String? notes,
  }) async {
    try {
      final res = await _client.rpc(
        'generate_reward_qr_lot',
        params: {
          'p_business_id': businessId,
          'p_product_id': productId,
          'p_quantity': quantity,
          'p_points': ?points,
          if (expiresAt != null)
            'p_expires_at': expiresAt.toUtc().toIso8601String(),
          if (notes != null && notes.trim().isNotEmpty) 'p_notes': notes.trim(),
        },
      );
      return Map<String, dynamic>.from(res as Map);
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  Future<void> revokeQrTarget({
    required String businessId,
    String? lotId,
    String? qrCodeId,
  }) async {
    try {
      await _client.rpc(
        'revoke_reward_qr_target',
        params: {
          'p_business_id': businessId,
          'p_lot_id': ?lotId,
          'p_qr_code_id': ?qrCodeId,
        },
      );
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  Future<List<Map<String, dynamic>>> fetchManufacturerLots({
    required String businessId,
    int page = 0,
    int pageSize = 20,
  }) async {
    try {
      final from = page * pageSize;
      final to = from + pageSize;
      final res = await _client
          .from('reward_qr_lots')
          .select('*, products(name, sku, finishing_code, dimension, thickness)')
          .eq('manufacturer_business_id', businessId)
          .order('created_at', ascending: false)
          .range(from, to);
      return List<Map<String, dynamic>>.from(res);
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  Future<List<Map<String, dynamic>>> fetchLotQrCodes({
    required String lotId,
    int page = 0,
    int pageSize = 50,
  }) async {
    try {
      final from = page * pageSize;
      final to = from + pageSize;
      final res = await _client
          .from('reward_qr_codes')
          .select('*')
          .eq('lot_id', lotId)
          .order('created_at', ascending: true)
          .range(from, to);
      return List<Map<String, dynamic>>.from(res);
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  Future<List<Map<String, dynamic>>> fetchAllLotQrCodesForExport({
    required String lotId,
  }) async {
    try {
      final all = <Map<String, dynamic>>[];
      const batchSize = 1000;
      var offset = 0;
      while (true) {
        final batch = await _client
            .from('reward_qr_codes')
            .select('*')
            .eq('lot_id', lotId)
            .order('created_at', ascending: true)
            .range(offset, offset + batchSize - 1);
        final rows = List<Map<String, dynamic>>.from(batch);
        all.addAll(rows);
        if (rows.length < batchSize) break;
        offset += batchSize;
      }
      return all;
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  Future<List<Map<String, dynamic>>> fetchManufacturerClaims({
    required String businessId,
    String? carpenterUserId,
    String? status,
    int page = 0,
    int pageSize = 20,
  }) async {
    try {
      var query = _client
          .from('reward_claims')
          .select(
            '*, reward_qr_lots(lot_code), products(name, sku, finishing_code, dimension, thickness), reward_qr_codes(token), '
            'profiles!reward_claims_carpenter_user_id_fkey(first_name, last_name, mobile)',
          )
          .eq('manufacturer_business_id', businessId);
      if (carpenterUserId != null && carpenterUserId.isNotEmpty) {
        query = query.eq('carpenter_user_id', carpenterUserId);
      }
      if (status != null && status.isNotEmpty) {
        query = query.eq('status', status);
      }
      final from = page * pageSize;
      final to = from + pageSize;
      final res = await query
          .order('created_at', ascending: false)
          .range(from, to);
      return List<Map<String, dynamic>>.from(res);
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  Future<List<Map<String, dynamic>>> fetchManufacturerRedemptions({
    required String businessId,
    String? carpenterUserId,
    String? status,
    int page = 0,
    int pageSize = 20,
  }) async {
    try {
      var query = _client
          .from('reward_redemptions')
          .select(
            '*, profiles!reward_redemptions_carpenter_user_id_fkey(first_name, last_name, mobile)',
          )
          .eq('manufacturer_business_id', businessId);
      if (carpenterUserId != null && carpenterUserId.isNotEmpty) {
        query = query.eq('carpenter_user_id', carpenterUserId);
      }
      if (status != null && status.isNotEmpty) {
        query = query.eq('status', status);
      }
      final from = page * pageSize;
      final to = from + pageSize;
      final res = await query
          .order('created_at', ascending: false)
          .range(from, to);
      return List<Map<String, dynamic>>.from(res);
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  Future<List<Map<String, dynamic>>> investigateRewardQr({
    required String businessId,
    required String query,
  }) async {
    try {
      final res = await _client.rpc(
        'investigate_reward_qr',
        params: {
          'p_business_id': businessId,
          'p_query': query,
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

  Future<Map<String, dynamic>> getManufacturerCarpenterRewardSummary({
    required String businessId,
    required String carpenterUserId,
  }) async {
    try {
      final res = await _client.rpc(
        'get_manufacturer_carpenter_reward_summary',
        params: {
          'p_business_id': businessId,
          'p_carpenter_user_id': carpenterUserId,
        },
      );
      return Map<String, dynamic>.from(res as Map);
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  Future<Map<String, dynamic>> reviewClaim({
    required String claimId,
    required bool approve,
    String? reason,
  }) async {
    try {
      final res = await _client.rpc(
        'review_reward_claim',
        params: {
          'p_claim_id': claimId,
          'p_approve': approve,
          if (reason != null && reason.trim().isNotEmpty)
            'p_reason': reason.trim(),
        },
      );
      return Map<String, dynamic>.from(res as Map);
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  Future<Map<String, dynamic>> reviewRedemption({
    required String redemptionId,
    required String status,
    String? reason,
  }) async {
    try {
      final res = await _client.rpc(
        'review_reward_redemption',
        params: {
          'p_redemption_id': redemptionId,
          'p_status': status,
          if (reason != null && reason.trim().isNotEmpty)
            'p_reason': reason.trim(),
        },
      );
      return Map<String, dynamic>.from(res as Map);
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  Future<Map<String, dynamic>> claimRewardQr(String token) async {
    try {
      final res = await _client.rpc(
        'claim_reward_qr',
        params: {'p_token': token},
      );
      return Map<String, dynamic>.from(res as Map);
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  Future<List<Map<String, dynamic>>> fetchCarpenterBalances() async {
    try {
      final res = await _client
          .from('carpenter_reward_balances')
          .select('*, businesses(business_name)')
          .order('available_points', ascending: false);
      return List<Map<String, dynamic>>.from(res);
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  Future<List<Map<String, dynamic>>> fetchEnabledConfigsForCarpenters() async {
    try {
      final res = await _client
          .from('reward_program_configs')
          .select('*, businesses(business_name)')
          .eq('admin_allowed', true)
          .eq('is_enabled', true);
      return List<Map<String, dynamic>>.from(res);
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  Future<List<Map<String, dynamic>>> fetchCarpenterClaims({
    int page = 0,
    int pageSize = 20,
  }) async {
    try {
      final from = page * pageSize;
      final to = from + pageSize;
      final res = await _client
          .from('reward_claims')
          .select(
            '*, reward_qr_lots(lot_code), products(name, sku, finishing_code, dimension, thickness), businesses(business_name)',
          )
          .order('created_at', ascending: false)
          .range(from, to);
      return List<Map<String, dynamic>>.from(res);
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  Future<List<Map<String, dynamic>>> fetchCarpenterRedemptions({
    int page = 0,
    int pageSize = 20,
  }) async {
    try {
      final from = page * pageSize;
      final to = from + pageSize;
      final res = await _client
          .from('reward_redemptions')
          .select('*, businesses(business_name)')
          .order('created_at', ascending: false)
          .range(from, to);
      return List<Map<String, dynamic>>.from(res);
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  Future<Map<String, dynamic>> requestRedemption({
    required String manufacturerBusinessId,
    required int points,
    String? notes,
  }) async {
    try {
      final res = await _client.rpc(
        'request_reward_redemption',
        params: {
          'p_manufacturer_business_id': manufacturerBusinessId,
          'p_points': points,
          if (notes != null && notes.trim().isNotEmpty) 'p_notes': notes.trim(),
        },
      );
      return Map<String, dynamic>.from(res as Map);
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }
}
