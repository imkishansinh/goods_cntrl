import 'package:flutter/foundation.dart';

import '../../core/pagination/paginated_result.dart';
import '../../domain/enums/app_enums.dart';
import '../../domain/models/order.dart';
import '../services/supabase_order_service.dart';

class OrderRepository {
  OrderRepository(this._service);

  final SupabaseOrderService _service;

  /// Incremented whenever an order is created or updated so active tabs auto-refresh.
  final ValueNotifier<int> ordersRevision = ValueNotifier<int>(0);

  Future<PaginatedResult<OrderModel>> getOrdersForManufacturer(
    String manufacturerBusinessId, {
    OrderStatus? status,
    List<OrderStatus>? statuses,
    OrderType? orderType,
    String? carpenterUserId,
    bool pendingPaymentsOnly = false,
    int page = 0,
    int pageSize = PaginatedResult.defaultPageSize,
  }) async {
    final rows = await _service.fetchOrdersForManufacturer(
      manufacturerBusinessId,
      status: status,
      statuses: statuses,
      orderType: orderType,
      carpenterUserId: carpenterUserId,
      pendingPaymentsOnly: pendingPaymentsOnly,
      page: page,
      pageSize: pageSize,
    );
    return PaginatedResult.fromFetchedRows(
      rows.map(OrderModel.fromJson).toList(),
      page: page,
      pageSize: pageSize,
    );
  }

  Future<PaginatedResult<OrderModel>> getOrdersForDistributor(
    String distributorBusinessId, {
    OrderStatus? status,
    List<OrderStatus>? statuses,
    OrderType? orderType,
    bool directCarpenterOnly = false,
    bool actionableReceivablesOnly = false,
    bool pendingPaymentsOnly = false,
    int page = 0,
    int pageSize = PaginatedResult.defaultPageSize,
  }) async {
    final rows = await _service.fetchOrdersForDistributor(
      distributorBusinessId,
      status: status,
      statuses: statuses,
      orderType: orderType,
      directCarpenterOnly: directCarpenterOnly,
      actionableReceivablesOnly: actionableReceivablesOnly,
      pendingPaymentsOnly: pendingPaymentsOnly,
      page: page,
      pageSize: pageSize,
    );
    return PaginatedResult.fromFetchedRows(
      rows.map(OrderModel.fromJson).toList(),
      page: page,
      pageSize: pageSize,
    );
  }

  Future<PaginatedResult<OrderModel>> getOrdersForDealer(
    String dealerBusinessId, {
    OrderStatus? status,
    List<OrderStatus>? statuses,
    OrderType? orderType,
    bool pendingPaymentsOnly = false,
    int page = 0,
    int pageSize = PaginatedResult.defaultPageSize,
  }) async {
    final rows = await _service.fetchOrdersForDealer(
      dealerBusinessId,
      status: status,
      statuses: statuses,
      orderType: orderType,
      pendingPaymentsOnly: pendingPaymentsOnly,
      page: page,
      pageSize: pageSize,
    );
    return PaginatedResult.fromFetchedRows(
      rows.map(OrderModel.fromJson).toList(),
      page: page,
      pageSize: pageSize,
    );
  }

  Future<PaginatedResult<OrderModel>> getOrdersForCarpenter(
    String carpenterUserId, {
    OrderStatus? status,
    List<OrderStatus>? statuses,
    int page = 0,
    int pageSize = PaginatedResult.defaultPageSize,
  }) async {
    final rows = await _service.fetchOrdersForCarpenter(
      carpenterUserId,
      status: status,
      statuses: statuses,
      page: page,
      pageSize: pageSize,
    );
    return PaginatedResult.fromFetchedRows(
      rows.map(OrderModel.fromJson).toList(),
      page: page,
      pageSize: pageSize,
    );
  }

  Future<OrderModel?> getOrderById(
    String orderId, {
    required bool includeGuest,
  }) async {
    final row = await _service.fetchOrderById(
      orderId,
      includeGuest: includeGuest,
    );
    return row == null ? null : OrderModel.fromJson(row);
  }

  Future<List<OrderStatusHistoryEntry>> getOrderStatusHistory(
    String orderId,
  ) async {
    final rows = await _service.fetchOrderStatusHistory(orderId);
    return rows.map(OrderStatusHistoryEntry.fromJson).toList();
  }

  Future<String> createOrder({
    required String manufacturerBusinessId,
    required String carpenterUserId,
    required List<OrderItemDraft> items,
    String? distributorBusinessId,
    String? dealerBusinessId,
    String? notes,
    String? guestName,
    String? guestMobile,
    String? guestAddress,
    String? guestPincode,
    String? guestNotes,
  }) async {
    final id = await _service.createOrderWithItems(
      manufacturerBusinessId: manufacturerBusinessId,
      carpenterUserId: carpenterUserId,
      items: items.map((e) => e.toRpcJson()).toList(),
      distributorBusinessId: distributorBusinessId,
      dealerBusinessId: dealerBusinessId,
      notes: notes,
      guestName: guestName,
      guestMobile: guestMobile,
      guestAddress: guestAddress,
      guestPincode: guestPincode,
      guestNotes: guestNotes,
    );
    ordersRevision.value++;
    return id;
  }

  Future<String> createDistributorOrder({
    required String manufacturerBusinessId,
    required String distributorBusinessId,
    required List<OrderItemDraft> items,
    String? notes,
  }) async {
    final id = await _service.createDistributorOrderWithItems(
      manufacturerBusinessId: manufacturerBusinessId,
      distributorBusinessId: distributorBusinessId,
      items: items.map((e) => e.toRpcJson()).toList(),
      notes: notes,
    );
    ordersRevision.value++;
    return id;
  }

  Future<String> createDealerOrder({
    required String manufacturerBusinessId,
    required String distributorBusinessId,
    required String dealerBusinessId,
    required List<OrderItemDraft> items,
    String? notes,
  }) async {
    final id = await _service.createDealerOrderWithItems(
      manufacturerBusinessId: manufacturerBusinessId,
      distributorBusinessId: distributorBusinessId,
      dealerBusinessId: dealerBusinessId,
      items: items.map((e) => e.toRpcJson()).toList(),
      notes: notes,
    );
    ordersRevision.value++;
    return id;
  }

  Future<void> updateOrderStatus({
    required String orderId,
    required OrderStatus status,
    PaymentStatus? paymentStatus,
    DateTime? paymentDueDate,
    String? paymentNotes,
  }) async {
    await _service.updateOrderStatus(
      orderId: orderId,
      status: status,
      paymentStatus: paymentStatus,
      paymentDueDate: paymentDueDate,
      paymentNotes: paymentNotes,
    );
    ordersRevision.value++;
  }

  Future<void> markPaymentPaid(String orderId) async {
    await _service.markPaymentPaid(orderId);
    ordersRevision.value++;
  }
}
