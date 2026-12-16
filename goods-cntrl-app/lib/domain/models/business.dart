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
    this.kycPolicy = KycPolicy.optional,
    this.address,
    this.pincode,
    this.createdBy,
    this.createdAt,
  });

  final String id;
  final String businessName;
  final BusinessType businessType;
  final BusinessStatus status;
  final String uniqueCode;
  final KycPolicy kycPolicy;
  final String? address;
  final String? pincode;
  final String? createdBy;
  final DateTime? createdAt;

  String? get formattedAddress {
    final addr = address?.trim() ?? '';
    final pin = pincode?.trim() ?? '';
    if (addr.isEmpty && pin.isEmpty) return null;
    if (addr.isEmpty) return pin;
    if (pin.isEmpty) return addr;
    return '$addr - $pin';
  }

  factory Business.fromJson(Map<String, dynamic> json) {
    return Business(
      id: json['id'] as String,
      businessName: json['business_name'] as String? ?? '',
      businessType: BusinessType.fromDb(json['business_type'] as String? ?? 'MANUFACTURER'),
      status: BusinessStatus.fromDb(json['status'] as String? ?? 'PENDING'),
      uniqueCode: json['business_unique_code'] as String? ?? '',
      kycPolicy: KycPolicy.fromDb(json['kyc_policy'] as String? ?? 'OPTIONAL'),
      address: json['address'] as String?,
      pincode: json['pincode'] as String?,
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
        kycPolicy,
        address,
        pincode,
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
      accessStatus: AccessStatus.fromDb(json['access_status'] as String? ?? 'PENDING'),
      business: businessMap != null ? Business.fromJson(businessMap) : null,
    );
  }

  @override
  List<Object?> get props => [id, userId, businessId, userRole, accessStatus, business];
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

  factory ManufacturerDistributorConnection.fromJson(Map<String, dynamic> json) {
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
  });

  final UserProfile profile;
  final Business? business;
  final ManufacturerDistributorConnection? connection;

  bool get isDistributor => profile.userType == UserType.distributor;
  bool get isCarpenter => profile.userType == UserType.carpenter;
  bool get isPendingApproval => connection?.status == AccessStatus.pending;

  bool matchesQuery(String rawQuery) {
    final q = rawQuery.trim().toLowerCase();
    if (q.isEmpty) return true;
    return profile.firstName.toLowerCase().contains(q) ||
        profile.lastName.toLowerCase().contains(q) ||
        profile.fullName.toLowerCase().contains(q) ||
        profile.mobile.toLowerCase().contains(q) ||
        (business?.businessName.toLowerCase().contains(q) ?? false);
  }

  @override
  List<Object?> get props => [profile, business, connection];
}
