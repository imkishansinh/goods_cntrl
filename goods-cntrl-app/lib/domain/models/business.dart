import 'package:equatable/equatable.dart';

import '../enums/app_enums.dart';
import 'user_profile.dart';

class Business extends Equatable {
  const Business({
    required this.id,
    required this.businessName,
    required this.businessType,
    required this.status,
    required this.uniqueCode,
    this.shortCode,
    this.gstNumber,
    this.kycPolicy = KycPolicy.optional,
    this.address,
    this.pincode,
    this.latitude,
    this.longitude,
    this.locationCapturedAt,
    this.visitingCardFrontPath,
    this.visitingCardBackPath,
    this.createdBy,
    this.createdAt,
  });

  final String id;
  final String businessName;
  final BusinessType businessType;
  final BusinessStatus status;
  final String uniqueCode;
  final String? shortCode;
  final String? gstNumber;
  final KycPolicy kycPolicy;
  final String? address;
  final String? pincode;
  final double? latitude;
  final double? longitude;
  final DateTime? locationCapturedAt;
  final String? visitingCardFrontPath;
  final String? visitingCardBackPath;
  final String? createdBy;
  final DateTime? createdAt;

  bool get hasGpsLocation => latitude != null && longitude != null;

  String? get googleMapsUrl => hasGpsLocation
      ? 'https://www.google.com/maps/search/?api=1&query=$latitude,$longitude'
      : null;

  String? get formattedAddress {
    final addr = address?.trim() ?? '';
    final pin = pincode?.trim() ?? '';
    if (addr.isEmpty && pin.isEmpty) return null;
    if (addr.isEmpty) return pin;
    if (pin.isEmpty) return addr;
    return '$addr - $pin';
  }

  String get displayNameWithShortCode {
    final sc = shortCode?.trim() ?? '';
    return sc.isEmpty ? businessName : '$businessName ($sc)';
  }

  factory Business.fromJson(Map<String, dynamic> json) {
    return Business(
      id: json['id'] as String,
      businessName: json['business_name'] as String? ?? '',
      businessType:
          BusinessType.fromDb(json['business_type'] as String? ?? 'MANUFACTURER'),
      status: BusinessStatus.fromDb(json['status'] as String? ?? 'PENDING'),
      uniqueCode: json['business_unique_code'] as String? ?? '',
      shortCode: json['short_code'] as String?,
      gstNumber: json['gst_number'] as String?,
      kycPolicy: KycPolicy.fromDb(json['kyc_policy'] as String? ?? 'OPTIONAL'),
      address: json['address'] as String?,
      pincode: json['pincode'] as String?,
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      locationCapturedAt: json['location_captured_at'] != null
          ? DateTime.tryParse(json['location_captured_at'] as String)
          : null,
      visitingCardFrontPath: json['visiting_card_front_path'] as String?,
      visitingCardBackPath: json['visiting_card_back_path'] as String?,
      createdBy: json['created_by'] as String?,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'] as String)
          : null,
    );
  }

  @override
  List<Object?> get props => [
        id,
        businessName,
        businessType,
        status,
        uniqueCode,
        shortCode,
        gstNumber,
        kycPolicy,
        address,
        pincode,
        latitude,
        longitude,
        locationCapturedAt,
        visitingCardFrontPath,
        visitingCardBackPath,
        createdBy,
        createdAt,
      ];
}

class UserBusiness extends Equatable {
  const UserBusiness({
    required this.id,
    required this.userId,
    required this.businessId,
    required this.userRole,
    required this.accessStatus,
    this.business,
  });

  final String id;
  final String userId;
  final String businessId;
  final BusinessRole userRole;
  final AccessStatus accessStatus;
  final Business? business;

  factory UserBusiness.fromJson(Map<String, dynamic> json) {
    final businessMap = json['businesses'] as Map<String, dynamic>?;
    return UserBusiness(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      businessId: json['business_id'] as String,
      userRole: BusinessRole.fromDb(json['user_role'] as String? ?? 'MO'),
      accessStatus:
          AccessStatus.fromDb(json['access_status'] as String? ?? 'PENDING'),
      business: businessMap != null ? Business.fromJson(businessMap) : null,
    );
  }

  @override
  List<Object?> get props =>
      [id, userId, businessId, userRole, accessStatus, business];
}

class InviteValidationResult extends Equatable {
  const InviteValidationResult({
    required this.businessId,
    required this.businessName,
    required this.businessType,
    this.effectiveKycPolicy = KycPolicy.optional,
  });

  final String businessId;
  final String businessName;
  final BusinessType businessType;
  final KycPolicy effectiveKycPolicy;

  factory InviteValidationResult.fromJson(Map<String, dynamic> json) {
    return InviteValidationResult(
      businessId: json['business_id'] as String,
      businessName: json['business_name'] as String,
      businessType: BusinessType.fromDb(json['business_type'] as String),
      effectiveKycPolicy: KycPolicy.fromDb(
        json['effective_kyc_policy'] as String? ?? 'OPTIONAL',
      ),
    );
  }

  @override
  List<Object?> get props => [
        businessId,
        businessName,
        businessType,
        effectiveKycPolicy,
      ];
}

class ManufacturerDistributorConnection extends Equatable {
  const ManufacturerDistributorConnection({
    required this.id,
    required this.manufacturerBusinessId,
    required this.distributorBusinessId,
    required this.status,
    this.distributorBusiness,
    this.manufacturerBusiness,
    this.createdAt,
  });

  final String id;
  final String manufacturerBusinessId;
  final String distributorBusinessId;
  final AccessStatus status;
  final Business? distributorBusiness;
  final Business? manufacturerBusiness;
  final DateTime? createdAt;

  factory ManufacturerDistributorConnection.fromJson(
    Map<String, dynamic> json,
  ) {
    final distMap = json['distributor'] as Map<String, dynamic>?;
    final mfgMap = json['manufacturer'] as Map<String, dynamic>?;
    return ManufacturerDistributorConnection(
      id: json['id'] as String,
      manufacturerBusinessId: json['manufacturer_business_id'] as String,
      distributorBusinessId: json['distributor_business_id'] as String,
      status: AccessStatus.fromDb(json['status'] as String? ?? 'PENDING'),
      distributorBusiness: distMap != null ? Business.fromJson(distMap) : null,
      manufacturerBusiness: mfgMap != null ? Business.fromJson(mfgMap) : null,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'] as String)
          : null,
    );
  }

  @override
  List<Object?> get props => [
        id,
        manufacturerBusinessId,
        distributorBusinessId,
        status,
        distributorBusiness,
        manufacturerBusiness,
        createdAt,
      ];
}

class DistributorDealerConnection extends Equatable {
  const DistributorDealerConnection({
    required this.id,
    required this.distributorBusinessId,
    required this.dealerBusinessId,
    required this.status,
    this.distributorBusiness,
    this.dealerBusiness,
    this.dealerOwnerProfile,
    this.createdAt,
  });

  final String id;
  final String distributorBusinessId;
  final String dealerBusinessId;
  final AccessStatus status;
  final Business? distributorBusiness;
  final Business? dealerBusiness;
  final UserProfile? dealerOwnerProfile;
  final DateTime? createdAt;

  factory DistributorDealerConnection.fromJson(Map<String, dynamic> json) {
    final distMap = json['distributor'] as Map<String, dynamic>?;
    final dealerMap = json['dealer'] as Map<String, dynamic>?;
    return DistributorDealerConnection(
      id: json['id'] as String,
      distributorBusinessId: json['distributor_business_id'] as String,
      dealerBusinessId: json['dealer_business_id'] as String,
      status: AccessStatus.fromDb(json['status'] as String? ?? 'PENDING'),
      distributorBusiness: distMap != null ? Business.fromJson(distMap) : null,
      dealerBusiness: dealerMap != null ? Business.fromJson(dealerMap) : null,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'] as String)
          : null,
    );
  }

  @override
  List<Object?> get props => [
        id,
        distributorBusinessId,
        dealerBusinessId,
        status,
        distributorBusiness,
        dealerBusiness,
        dealerOwnerProfile,
        createdAt,
      ];
}

class CarpenterOrderPartner extends Equatable {
  const CarpenterOrderPartner({
    required this.partnerBusinessId,
    required this.partnerBusinessName,
    required this.partnerBusinessType,
    required this.upstreamDistributorId,
    required this.manufacturerIds,
    this.partnerShortCode,
  });

  final String partnerBusinessId;
  final String partnerBusinessName;
  final BusinessType partnerBusinessType;
  final String? partnerShortCode;
  final String upstreamDistributorId;
  final Set<String> manufacturerIds;

  bool get isDealer => partnerBusinessType == BusinessType.dealer;

  String get displayLabel {
    final role = partnerBusinessType.label;
    final sc = partnerShortCode?.trim() ?? '';
    final name = sc.isEmpty ? partnerBusinessName : '$partnerBusinessName ($sc)';
    return '$name • $role';
  }

  factory CarpenterOrderPartner.fromJson(Map<String, dynamic> json) {
    final rawMfgs = json['manufacturer_ids'] as List<dynamic>? ?? const [];
    return CarpenterOrderPartner(
      partnerBusinessId: json['partner_business_id'] as String,
      partnerBusinessName: json['partner_business_name'] as String? ?? '',
      partnerBusinessType: BusinessType.fromDb(
        json['partner_business_type'] as String? ?? 'DISTRIBUTOR',
      ),
      partnerShortCode: json['partner_short_code'] as String?,
      upstreamDistributorId: json['upstream_distributor_id'] as String,
      manufacturerIds: rawMfgs.map((e) => e.toString()).toSet(),
    );
  }

  @override
  List<Object?> get props => [
        partnerBusinessId,
        partnerBusinessName,
        partnerBusinessType,
        partnerShortCode,
        upstreamDistributorId,
        manufacturerIds,
      ];
}

class OrderOfferSlab extends Equatable {
  const OrderOfferSlab({
    required this.payWithinDays,
    required this.discountPercent,
  });

  final int payWithinDays;
  final double discountPercent;

  String get formattedDiscount {
    if (discountPercent % 1 == 0) {
      return '${discountPercent.toInt()}%';
    }
    return '${discountPercent.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '')}%';
  }

  Map<String, dynamic> toJson() => {
        'pay_within_days': payWithinDays,
        'discount_percent': discountPercent,
      };

  factory OrderOfferSlab.fromJson(Map<String, dynamic> json) {
    return OrderOfferSlab(
      payWithinDays: (json['pay_within_days'] as num?)?.toInt() ?? 30,
      discountPercent: (json['discount_percent'] as num?)?.toDouble() ?? 0,
    );
  }

  @override
  List<Object?> get props => [payWithinDays, discountPercent];
}

class ManufacturerOrderOffer extends Equatable {
  const ManufacturerOrderOffer({
    required this.manufacturerBusinessId,
    required this.isEnabled,
    required this.minBillAmount,
    required this.slabs,
    this.manufacturerName,
  });

  final String manufacturerBusinessId;
  final String? manufacturerName;
  final bool isEnabled;
  final double minBillAmount;
  final List<OrderOfferSlab> slabs;

  bool get hasActiveOffers => isEnabled && slabs.isNotEmpty;

  factory ManufacturerOrderOffer.fromJson(Map<String, dynamic> json) {
    final rawSlabs = json['slabs'] as List<dynamic>? ?? const [];
    return ManufacturerOrderOffer(
      manufacturerBusinessId: json['manufacturer_business_id'] as String,
      manufacturerName: json['manufacturer_name'] as String?,
      isEnabled: json['is_enabled'] as bool? ?? false,
      minBillAmount: (json['min_bill_amount'] as num?)?.toDouble() ?? 0,
      slabs: rawSlabs
          .map((e) => OrderOfferSlab.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
    );
  }

  @override
  List<Object?> get props => [
        manufacturerBusinessId,
        manufacturerName,
        isEnabled,
        minBillAmount,
        slabs,
      ];
}

class OrderingCarpenterSummary extends Equatable {
  const OrderingCarpenterSummary({
    required this.carpenterId,
    required this.firstName,
    required this.lastName,
    required this.mobile,
    required this.orderCount,
    this.nickName,
    this.address,
    this.pincode,
    this.photoUrl,
    this.lastOrderAt,
  });

  final String carpenterId;
  final String firstName;
  final String lastName;
  final String? nickName;
  final String mobile;
  final String? address;
  final String? pincode;
  final String? photoUrl;
  final int orderCount;
  final DateTime? lastOrderAt;

  String get fullName => '$firstName $lastName'.trim();

  factory OrderingCarpenterSummary.fromJson(Map<String, dynamic> json) {
    return OrderingCarpenterSummary(
      carpenterId: json['carpenter_id'] as String,
      firstName: json['first_name'] as String? ?? '',
      lastName: json['last_name'] as String? ?? '',
      nickName: json['nick_name'] as String?,
      mobile: json['mobile'] as String? ?? '',
      address: json['address'] as String?,
      pincode: json['pincode'] as String?,
      photoUrl: json['photo_url'] as String?,
      orderCount: (json['order_count'] as num?)?.toInt() ?? 0,
      lastOrderAt: json['last_order_at'] != null
          ? DateTime.tryParse(json['last_order_at'] as String)
          : null,
    );
  }

  @override
  List<Object?> get props => [
        carpenterId,
        firstName,
        lastName,
        nickName,
        mobile,
        address,
        pincode,
        photoUrl,
        orderCount,
        lastOrderAt,
      ];
}

class NetworkMemberItem extends Equatable {
  const NetworkMemberItem({
    required this.profile,
    this.business,
    this.connection,
    this.dealerConnection,
    this.parentDistributorName,
  });

  final UserProfile profile;
  final Business? business;
  final ManufacturerDistributorConnection? connection;
  final DistributorDealerConnection? dealerConnection;
  final String? parentDistributorName;

  bool get isDistributor => profile.userType == UserType.distributor;
  bool get isDealer => profile.userType == UserType.dealer;
  bool get isCarpenter => profile.userType == UserType.carpenter;
  bool get isPendingApproval =>
      connection?.status == AccessStatus.pending ||
      dealerConnection?.status == AccessStatus.pending;

  AccessStatus? get effectiveAccessStatus =>
      connection?.status ?? dealerConnection?.status;

  bool matchesQuery(String rawQuery) {
    final q = rawQuery.trim().toLowerCase();
    if (q.isEmpty) return true;
    return profile.firstName.toLowerCase().contains(q) ||
        profile.lastName.toLowerCase().contains(q) ||
        profile.fullName.toLowerCase().contains(q) ||
        profile.mobile.toLowerCase().contains(q) ||
        (business?.businessName.toLowerCase().contains(q) ?? false) ||
        (business?.shortCode?.toLowerCase().contains(q) ?? false);
  }

  @override
  List<Object?> get props => [
        profile,
        business,
        connection,
        dealerConnection,
        parentDistributorName,
      ];
}
