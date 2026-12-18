import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/errors/failures.dart';

class SupabaseProductService {
  SupabaseProductService(this._client);

  final SupabaseClient _client;

  Future<List<Map<String, dynamic>>> fetchProducts({
    String? manufacturerBusinessId,
    bool activeOnly = false,
    String? searchQuery,
    int page = 0,
    int pageSize = 20,
  }) async {
    try {
      var query = _client.from('products').select('*, businesses(business_name)');
      if (manufacturerBusinessId != null) {
        query = query.eq('manufacturer_business_id', manufacturerBusinessId);
      }
      if (activeOnly) {
        query = query.eq('is_active', true);
      }
      if (searchQuery != null && searchQuery.trim().isNotEmpty) {
        final q = searchQuery.trim();
        query = query.or('name.ilike.%$q%,sku.ilike.%$q%,description.ilike.%$q%');
      }
      final from = page * pageSize;
      final to = from + pageSize; // fetch pageSize + 1 rows to detect hasMore
      final res = await query
          .order('created_at', ascending: false)
          .range(from, to);
      return List<Map<String, dynamic>>.from(res);
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  Future<Map<String, dynamic>> createProduct({
    required String manufacturerBusinessId,
    required String name,
    String? description,
    String? sku,
    String? unit,
    String? dimension,
    String? thickness,
    String? pdfUrl,
    int rewardPoints = 0,
  }) async {
    try {
      return await _client
          .from('products')
          .insert({
            'manufacturer_business_id': manufacturerBusinessId,
            'name': name.trim(),
            'description': (description != null && description.trim().isNotEmpty)
                ? description.trim()
                : null,
            'sku': (sku != null && sku.trim().isNotEmpty) ? sku.trim() : null,
            'unit': (unit != null && unit.trim().isNotEmpty) ? unit.trim() : null,
            'dimension': (dimension != null && dimension.trim().isNotEmpty)
                ? dimension.trim()
                : null,
            'thickness': (thickness != null && thickness.trim().isNotEmpty)
                ? thickness.trim()
                : null,
            'pdf_url': (pdfUrl != null && pdfUrl.trim().isNotEmpty)
                ? pdfUrl.trim()
                : null,
            'reward_points': rewardPoints < 0 ? 0 : rewardPoints,
          })
          .select('*, businesses(business_name)')
          .single();
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  Future<Map<String, dynamic>> updateProduct({
    required String productId,
    required String name,
    String? description,
    String? sku,
    String? unit,
    String? dimension,
    String? thickness,
    String? pdfUrl,
    int? rewardPoints,
    required bool isActive,
  }) async {
    try {
      return await _client
          .from('products')
          .update({
            'name': name.trim(),
            'description': (description != null && description.trim().isNotEmpty)
                ? description.trim()
                : null,
            'sku': (sku != null && sku.trim().isNotEmpty) ? sku.trim() : null,
            'unit': (unit != null && unit.trim().isNotEmpty) ? unit.trim() : null,
            'dimension': (dimension != null && dimension.trim().isNotEmpty)
                ? dimension.trim()
                : null,
            'thickness': (thickness != null && thickness.trim().isNotEmpty)
                ? thickness.trim()
                : null,
            'pdf_url': (pdfUrl != null && pdfUrl.trim().isNotEmpty)
                ? pdfUrl.trim()
                : null,
            if (rewardPoints != null)
              'reward_points': rewardPoints < 0 ? 0 : rewardPoints,
            'is_active': isActive,
          })
          .eq('id', productId)
          .select('*, businesses(business_name)')
          .single();
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }
}
