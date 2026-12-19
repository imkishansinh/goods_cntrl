import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/errors/failures.dart';
import '../../domain/enums/app_enums.dart';

class SupabaseOrderService {
  SupabaseOrderService(this._client);

  final SupabaseClient _client;

  static const _selectWithGuest = '''
    *,
    order_items(*, products(name, unit, sku, finishing_code, dimension, thickness)),
    manufacturer:businesses!orders_manufacturer_business_id_fkey(business_name),
    distributor:businesses!orders_distributor_business_id_fkey(business_name),
    dealer:businesses!orders_dealer_business_id_fkey(business_name),
    carpenter:profiles!orders_carpenter_user_id_fkey(first_name, last_name, mobile),
    order_guests(guests(*))
  ''';

  /// Distributor & Dealer queries intentionally exclude order_guests/guests (also blocked by RLS).
  static const _selectWithoutGuest = '''
    *,
    order_items(*, products(name, unit, sku, finishing_code, dimension, thickness)),
    manufacturer:businesses!orders_manufacturer_business_id_fkey(business_name),
    distributor:businesses!orders_distributor_business_id_fkey(business_name),
    dealer:businesses!orders_dealer_business_id_fkey(business_name),
    carpenter:profiles!orders_carpenter_user_id_fkey(first_name, last_name, mobile)
  ''';

  Future<List<Map<String, dynamic>>> _fetchOrdersPageRpc({
    required String role,
    String? businessId,
    OrderType? orderType,
    OrderStatus? status,
    List<OrderStatus>? statuses,
    String? carpenterUserId,
    bool directCarpenterOnly = false,
    bool actionableReceivablesOnly = false,
    bool pendingPaymentsOnly = false,
    int page = 0,
    int pageSize = 20,
  }) async {
    try {
      final res = await _client.rpc(
        'get_orders_page',
        params: {
          'p_role': role,
          'p_business_id': businessId,
          'p_order_type': orderType?.dbValue,
          'p_status': status?.dbValue,
          'p_statuses': (statuses != null && statuses.isNotEmpty)
              ? statuses.map((s) => s.dbValue).toList(growable: false)
              : null,
          'p_carpenter_user_id':
              (carpenterUserId != null && carpenterUserId.isNotEmpty)
                  ? carpenterUserId
                  : null,
          'p_direct_carpenter_only': directCarpenterOnly,
          'p_actionable_receivables_only': actionableReceivablesOnly,
          'p_pending_payments_only': pendingPaymentsOnly,
          'p_page': page,
          'p_page_size': pageSize,
        },
      );
      if (res is List) {
        return res
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList(growable: false);
      }
      return const [];
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  Future<List<Map<String, dynamic>>> fetchOrdersForManufacturer(
    String manufacturerBusinessId, {
    OrderStatus? status,
    List<OrderStatus>? statuses,
    OrderType? orderType,
    String? carpenterUserId,
    bool pendingPaymentsOnly = false,
    int page = 0,
    int pageSize = 20,
  }) {
    return _fetchOrdersPageRpc(
      role: 'MANUFACTURER',
      businessId: manufacturerBusinessId,
      orderType: orderType,
      status: status,
      statuses: statuses,
      carpenterUserId: carpenterUserId,
      pendingPaymentsOnly: pendingPaymentsOnly,
      page: page,
      pageSize: pageSize,
    );
  }

  Future<List<Map<String, dynamic>>> fetchOrdersForDistributor(
    String distributorBusinessId, {
    OrderStatus? status,
    List<OrderStatus>? statuses,
    OrderType? orderType,
    bool directCarpenterOnly = false,
    bool actionableReceivablesOnly = false,
    bool pendingPaymentsOnly = false,
    int page = 0,
    int pageSize = 20,
  }) {
    return _fetchOrdersPageRpc(
      role: 'DISTRIBUTOR',
      businessId: distributorBusinessId,
      orderType: orderType,
      status: status,
      statuses: statuses,
      directCarpenterOnly: directCarpenterOnly,
      actionableReceivablesOnly: actionableReceivablesOnly,
      pendingPaymentsOnly: pendingPaymentsOnly,
      page: page,
      pageSize: pageSize,
    );
  }

  Future<List<Map<String, dynamic>>> fetchOrdersForDealer(
    String dealerBusinessId, {
    OrderStatus? status,
    List<OrderStatus>? statuses,
    OrderType? orderType,
    bool pendingPaymentsOnly = false,
    int page = 0,
    int pageSize = 20,
  }) {
    return _fetchOrdersPageRpc(
      role: 'DEALER',
      businessId: dealerBusinessId,
      orderType: orderType,
      status: status,
      statuses: statuses,
      pendingPaymentsOnly: pendingPaymentsOnly,
      page: page,
      pageSize: pageSize,
    );
  }

  Future<List<Map<String, dynamic>>> fetchOrdersForCarpenter(
    String carpenterUserId, {
    OrderStatus? status,
    List<OrderStatus>? statuses,
    int page = 0,
    int pageSize = 20,
  }) {
    return _fetchOrdersPageRpc(
      role: 'CARPENTER',
      status: status,
      statuses: statuses,
      page: page,
      pageSize: pageSize,
    );
  }

  Future<Map<String, dynamic>?> fetchOrderById(
    String orderId, {
    required bool includeGuest,
  }) async {
    try {
      final res = await _client
          .from('orders')
          .select(includeGuest ? _selectWithGuest : _selectWithoutGuest)
          .eq('id', orderId)
          .maybeSingle();
      return res;
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  Future<List<Map<String, dynamic>>> fetchOrderStatusHistory(
    String orderId,
  ) async {
    try {
      final res = await _client.rpc(
        'get_order_status_history',
        params: {'p_order_id': orderId},
      );
      return List<Map<String, dynamic>>.from(res as List);
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  Future<String> createOrderWithItems({
    required String manufacturerBusinessId,
    required String carpenterUserId,
    required List<Map<String, dynamic>> items,
    String? distributorBusinessId,
    String? dealerBusinessId,
    String? notes,
    String? guestName,
    String? guestMobile,
    String? guestAddress,
    String? guestPincode,
    String? guestNotes,
  }) async {
    try {
      final res = await _client.rpc(
        'create_order_with_items_v2',
        params: {
          'p_manufacturer_business_id': manufacturerBusinessId,
          'p_carpenter_user_id': carpenterUserId,
          'p_items': items,
          'p_distributor_business_id': distributorBusinessId,
          'p_dealer_business_id': dealerBusinessId,
          'p_notes': notes,
          'p_guest_name': guestName,
          'p_guest_mobile': guestMobile,
          'p_guest_address': guestAddress,
          'p_guest_pincode': guestPincode,
          'p_guest_notes': guestNotes,
        },
      );
      return res as String;
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  Future<String> createDistributorOrderWithItems({
    required String manufacturerBusinessId,
    required String distributorBusinessId,
    required List<Map<String, dynamic>> items,
    String? notes,
  }) async {
    try {
      final res = await _client.rpc(
        'create_distributor_order_with_items',
        params: {
          'p_manufacturer_business_id': manufacturerBusinessId,
          'p_distributor_business_id': distributorBusinessId,
          'p_items': items,
          'p_notes': notes,
        },
      );
      return res as String;
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  Future<String> createDealerOrderWithItems({
    required String manufacturerBusinessId,
    required String distributorBusinessId,
    required String dealerBusinessId,
    required List<Map<String, dynamic>> items,
    String? notes,
  }) async {
    try {
      final res = await _client.rpc(
        'create_dealer_order_with_items',
        params: {
          'p_manufacturer_business_id': manufacturerBusinessId,
          'p_distributor_business_id': distributorBusinessId,
          'p_dealer_business_id': dealerBusinessId,
          'p_items': items,
          'p_notes': notes,
        },
      );
      return res as String;
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  Future<void> updateOrderStatus({
    required String orderId,
    required OrderStatus status,
    PaymentStatus? paymentStatus,
    DateTime? paymentDueDate,
    String? paymentNotes,
  }) async {
    try {
      final payload = <String, dynamic>{
        'status': status.dbValue,
      };
      if (paymentStatus != null) {
        payload['payment_status'] = paymentStatus.dbValue;
      }
      if (paymentDueDate != null) {
        payload['payment_due_date'] =
            '${paymentDueDate.year.toString().padLeft(4, '0')}-'
            '${paymentDueDate.month.toString().padLeft(2, '0')}-'
            '${paymentDueDate.day.toString().padLeft(2, '0')}';
      }
      if (paymentNotes != null) {
        payload['payment_notes'] =
            paymentNotes.trim().isEmpty ? null : paymentNotes.trim();
      }
      await _client.from('orders').update(payload).eq('id', orderId);
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  Future<void> markPaymentPaid(String orderId) async {
    try {
      await _client.from('orders').update({
        'payment_status': PaymentStatus.paid.dbValue,
      }).eq('id', orderId);
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }
}
