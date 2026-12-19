import 'package:equatable/equatable.dart';

import '../enums/app_enums.dart';
import 'product.dart';

class GuestModel extends Equatable {
  const GuestModel({
    required this.id,
    required this.name,
    this.mobile,
    this.address,
    this.pincode,
    this.notes,
  });

  final String id;
  final String name;
  final String? mobile;
  final String? address;
  final String? pincode;
  final String? notes;

  String? get formattedAddress {
    final addr = address?.trim() ?? '';
    final pin = pincode?.trim() ?? '';
    if (addr.isEmpty && pin.isEmpty) return null;
    if (addr.isEmpty) return pin;
    if (pin.isEmpty) return addr;
    return '$addr - $pin';
  }

  factory GuestModel.fromJson(Map<String, dynamic> json) {
    return GuestModel(
      id: json['id'] as String,
      name: json['name'] as String? ?? '',
      mobile: json['mobile'] as String?,
      address: json['address'] as String?,
      pincode: json['pincode'] as String?,
      notes: json['notes'] as String?,
    );
  }

  @override
  List<Object?> get props => [id, name, mobile, address, pincode, notes];
}

class OrderItemModel extends Equatable {
  const OrderItemModel({
    required this.id,
    required this.orderId,
    required this.productId,
    required this.quantity,
    this.productName,
    this.productUnit,
    this.productSku,
    this.productFinishingCode,
    this.productDimension,
    this.productThickness,
    this.unitNote,
  });

  final String id;
  final String orderId;
  final String productId;
  final double quantity;
  final String? productName;
  final String? productUnit;
  final String? productSku;
  final String? productFinishingCode;
  final String? productDimension;
  final String? productThickness;
  final String? unitNote;

  String get formattedProductDisplayName => Product.formatDisplayTitle(
        name: productName ?? 'Product',
        productCode: productSku,
        finishingCode: productFinishingCode,
        dimension: productDimension,
        thickness: productThickness,
      );

  String get formattedQuantity {
    if (quantity % 1 == 0) return quantity.toInt().toString();
    return quantity
        .toStringAsFixed(2)
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }

  factory OrderItemModel.fromJson(Map<String, dynamic> json) {
    final productMap = json['products'] as Map<String, dynamic>?;
    return OrderItemModel(
      id: json['id'] as String,
      orderId: json['order_id'] as String,
      productId: json['product_id'] as String,
      quantity: (json['quantity'] as num).toDouble(),
      productName: productMap?['name'] as String?,
      productUnit: productMap?['unit'] as String?,
      productSku: productMap?['sku'] as String?,
      productFinishingCode: productMap?['finishing_code'] as String?,
      productDimension: productMap?['dimension'] as String?,
      productThickness: productMap?['thickness'] as String?,
      unitNote: json['unit_note'] as String?,
    );
  }

  @override
  List<Object?> get props => [
        id,
        orderId,
        productId,
        quantity,
        productName,
        productUnit,
        productSku,
        productFinishingCode,
        productDimension,
        productThickness,
        unitNote,
      ];
}

class OrderItemDraft extends Equatable {
  const OrderItemDraft({
    required this.productId,
    required this.productName,
    required this.quantity,
    this.unitNote,
  });

  final String productId;
  final String productName;
  final double quantity;
  final String? unitNote;

  Map<String, dynamic> toRpcJson() => {
        'product_id': productId,
        'quantity': quantity,
        if (unitNote != null && unitNote!.trim().isNotEmpty)
          'unit_note': unitNote!.trim(),
      };

  OrderItemDraft copyWith({double? quantity, String? unitNote}) {
    return OrderItemDraft(
      productId: productId,
      productName: productName,
      quantity: quantity ?? this.quantity,
      unitNote: unitNote ?? this.unitNote,
    );
  }

  @override
  List<Object?> get props => [productId, productName, quantity, unitNote];
}

class OrderStatusHistoryEntry extends Equatable {
  const OrderStatusHistoryEntry({
    required this.id,
    required this.orderId,
    required this.toStatus,
    required this.createdAt,
    this.fromStatus,
    this.changedByUserId,
    this.changedByName,
    this.changedByUserType,
    this.note,
  });

  final String id;
  final String orderId;
  final OrderStatus? fromStatus;
  final OrderStatus toStatus;
  final String? changedByUserId;
  final String? changedByName;
  final UserType? changedByUserType;
  final String? note;
  final DateTime createdAt;

  String get actorDisplayLabel {
    final name = changedByName?.trim() ?? '';
    final role = changedByUserType?.label;
    if (name.isEmpty) return role ?? 'System';
    if (role == null || role.isEmpty) return name;
    return '$name • $role';
  }

  factory OrderStatusHistoryEntry.fromJson(Map<String, dynamic> json) {
    final rawFrom = json['from_status'] as String?;
    final rawRole = json['changed_by_user_type'] as String?;
    return OrderStatusHistoryEntry(
      id: json['id'] as String,
      orderId: json['order_id'] as String,
      fromStatus: rawFrom != null ? OrderStatus.fromDb(rawFrom) : null,
      toStatus: OrderStatus.fromDb(json['to_status'] as String? ?? 'ORDERED'),
      changedByUserId: json['changed_by_user_id'] as String?,
      changedByName: json['changed_by_name'] as String?,
      changedByUserType: rawRole != null ? UserType.fromDb(rawRole) : null,
      note: json['note'] as String?,
      createdAt:
          DateTime.tryParse(json['created_at'] as String? ?? '') ??
          DateTime.now(),
    );
  }

  @override
  List<Object?> get props => [
        id,
        orderId,
        fromStatus,
        toStatus,
        changedByUserId,
        changedByName,
        changedByUserType,
        note,
        createdAt,
      ];
}

class OrderModel extends Equatable {
  const OrderModel({
    required this.id,
    required this.orderNumber,
    required this.manufacturerBusinessId,
    required this.distributorBusinessId,
    required this.placedByUserId,
    required this.status,
    required this.paymentStatus,
    required this.createdAt,
    this.orderType = OrderType.carpenter,
    this.dealerBusinessId,
    this.carpenterUserId,
    this.paymentDueDate,
    this.paymentNotes,
    this.notes,
    this.items = const [],
    this.manufacturerName,
    this.distributorName,
    this.dealerName,
    this.carpenterName,
    this.carpenterMobile,
    this.guest,
  });

  final String id;
  final String orderNumber;
  final OrderType orderType;
  final String manufacturerBusinessId;
  final String distributorBusinessId;
  final String? dealerBusinessId;
  final String? carpenterUserId;
  final String placedByUserId;
  final OrderStatus status;
  final PaymentStatus paymentStatus;
  final DateTime? paymentDueDate;
  final String? paymentNotes;
  final String? notes;
  final DateTime createdAt;
  final List<OrderItemModel> items;
  final String? manufacturerName;
  final String? distributorName;
  final String? dealerName;
  final String? carpenterName;
  final String? carpenterMobile;

  /// Only populated for Manufacturer and Carpenter queries (RLS blocks Distributors & Dealers).
  final GuestModel? guest;

  bool get isCarpenterOrder => orderType == OrderType.carpenter;
  bool get isDealerOrder => orderType == OrderType.dealer;
  bool get isDistributorOrder => orderType == OrderType.distributor;
  bool get isViaDealer => dealerBusinessId != null;

  bool get placedOnBehalf =>
      isCarpenterOrder &&
      carpenterUserId != null &&
      placedByUserId != carpenterUserId;

  /// Enforces 4-tier single-owner role action mapping:
  /// - Carpenter orders (ORD-C-) via Dealer -> actionable by Dealer only.
  /// - Carpenter orders (ORD-C-) direct to Distributor -> actionable by Distributor only.
  /// - Dealer orders (ORD-DL-) -> actionable by Distributor only.
  /// - Distributor orders (ORD-D-) -> actionable by Manufacturer only.
  bool canRoleAct(UserType role) {
    return switch (orderType) {
      OrderType.carpenter => dealerBusinessId != null
          ? role == UserType.dealer
          : role == UserType.distributor,
      OrderType.dealer => role == UserType.distributor,
      OrderType.distributor => role == UserType.manufacturer,
    };
  }

  factory OrderModel.fromJson(Map<String, dynamic> json) {
    final rawItems = json['order_items'] as List<dynamic>? ?? const [];
    final mfgMap = json['manufacturer'] as Map<String, dynamic>?;
    final distMap = json['distributor'] as Map<String, dynamic>?;
    final dealerMap = json['dealer'] as Map<String, dynamic>?;
    final carpMap = json['carpenter'] as Map<String, dynamic>?;

    GuestModel? parsedGuest;
    final rawOrderGuests = json['order_guests'];
    if (rawOrderGuests is Map<String, dynamic>) {
      final guestMap = rawOrderGuests['guests'] as Map<String, dynamic>?;
      if (guestMap != null) parsedGuest = GuestModel.fromJson(guestMap);
    } else if (rawOrderGuests is List && rawOrderGuests.isNotEmpty) {
      final first = rawOrderGuests.first as Map<String, dynamic>?;
      final guestMap = first?['guests'] as Map<String, dynamic>?;
      if (guestMap != null) parsedGuest = GuestModel.fromJson(guestMap);
    }

    final carpName = carpMap != null
        ? '${carpMap['first_name'] ?? ''} ${carpMap['last_name'] ?? ''}'.trim()
        : null;

    return OrderModel(
      id: json['id'] as String,
      orderNumber: json['order_number'] as String? ?? '',
      orderType: OrderType.fromDb(json['order_type'] as String? ?? 'CARPENTER'),
      manufacturerBusinessId: json['manufacturer_business_id'] as String,
      distributorBusinessId: json['distributor_business_id'] as String,
      dealerBusinessId: json['dealer_business_id'] as String?,
      carpenterUserId: json['carpenter_user_id'] as String?,
      placedByUserId: json['placed_by_user_id'] as String,
      status: OrderStatus.fromDb(json['status'] as String? ?? 'ORDERED'),
      paymentStatus: PaymentStatus.fromDb(
        json['payment_status'] as String? ?? 'NOT_APPLICABLE',
      ),
      paymentDueDate: json['payment_due_date'] != null
          ? DateTime.tryParse(json['payment_due_date'] as String)
          : null,
      paymentNotes: json['payment_notes'] as String?,
      notes: json['notes'] as String?,
      createdAt:
          DateTime.tryParse(json['created_at'] as String? ?? '') ??
          DateTime.now(),
      items: rawItems
          .map((e) => OrderItemModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      manufacturerName: mfgMap?['business_name'] as String?,
      distributorName: distMap?['business_name'] as String?,
      dealerName: dealerMap?['business_name'] as String?,
      carpenterName: carpName,
      carpenterMobile: carpMap?['mobile'] as String?,
      guest: parsedGuest,
    );
  }

  @override
  List<Object?> get props => [
        id,
        orderNumber,
        orderType,
        manufacturerBusinessId,
        distributorBusinessId,
        dealerBusinessId,
        carpenterUserId,
        placedByUserId,
        status,
        paymentStatus,
        paymentDueDate,
        paymentNotes,
        notes,
        createdAt,
        items,
        manufacturerName,
        distributorName,
        dealerName,
        carpenterName,
        carpenterMobile,
        guest,
      ];
}
