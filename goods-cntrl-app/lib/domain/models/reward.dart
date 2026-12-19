import 'package:equatable/equatable.dart';

import 'product.dart';
import 'user_profile.dart';

enum RewardQrStatus {
  active('ACTIVE', 'Active'),
  revoked('REVOKED', 'Revoked');

  const RewardQrStatus(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static RewardQrStatus fromDb(String value) => RewardQrStatus.values.firstWhere(
        (e) => e.dbValue == value.toUpperCase(),
        orElse: () => RewardQrStatus.active,
      );
}

enum RewardClaimStatus {
  pending('PENDING', 'Pending'),
  approved('APPROVED', 'Approved'),
  rejected('REJECTED', 'Rejected');

  const RewardClaimStatus(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static RewardClaimStatus fromDb(String value) =>
      RewardClaimStatus.values.firstWhere(
        (e) => e.dbValue == value.toUpperCase(),
        orElse: () => RewardClaimStatus.pending,
      );
}

enum RewardRedemptionStatus {
  pending('PENDING', 'Pending'),
  approved('APPROVED', 'Approved'),
  paid('PAID', 'Paid'),
  rejected('REJECTED', 'Rejected');

  const RewardRedemptionStatus(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static RewardRedemptionStatus fromDb(String value) =>
      RewardRedemptionStatus.values.firstWhere(
        (e) => e.dbValue == value.toUpperCase(),
        orElse: () => RewardRedemptionStatus.pending,
      );
}

class RewardProgramConfig extends Equatable {
  const RewardProgramConfig({
    required this.manufacturerBusinessId,
    required this.adminAllowed,
    required this.isEnabled,
    required this.autoApproveClaims,
    required this.minRedeemPoints,
    required this.maxRedeemPoints,
    required this.rupeesPerPoint,
    this.manufacturerName,
  });

  final String manufacturerBusinessId;
  final bool adminAllowed;
  final bool isEnabled;
  final bool autoApproveClaims;
  final int minRedeemPoints;
  final int maxRedeemPoints;
  final double rupeesPerPoint;
  final String? manufacturerName;

  double pointsToRupees(int points) => points * rupeesPerPoint;

  factory RewardProgramConfig.fromJson(Map<String, dynamic> json) {
    final businessMap = json['businesses'] as Map<String, dynamic>?;
    return RewardProgramConfig(
      manufacturerBusinessId: json['manufacturer_business_id'] as String,
      adminAllowed: json['admin_allowed'] as bool? ?? false,
      isEnabled: json['is_enabled'] as bool? ?? false,
      autoApproveClaims: json['auto_approve_claims'] as bool? ?? true,
      minRedeemPoints: (json['min_redeem_points'] as num?)?.toInt() ?? 100,
      maxRedeemPoints: (json['max_redeem_points'] as num?)?.toInt() ?? 10000,
      rupeesPerPoint: (json['rupees_per_point'] as num?)?.toDouble() ?? 1.0,
      manufacturerName: businessMap?['business_name'] as String?,
    );
  }

  @override
  List<Object?> get props => [
        manufacturerBusinessId,
        adminAllowed,
        isEnabled,
        autoApproveClaims,
        minRedeemPoints,
        maxRedeemPoints,
        rupeesPerPoint,
        manufacturerName,
      ];
}

class RewardQrLot extends Equatable {
  const RewardQrLot({
    required this.id,
    required this.lotCode,
    required this.manufacturerBusinessId,
    required this.productId,
    required this.points,
    required this.quantity,
    required this.status,
    this.expiresAt,
    this.notes,
    this.productName,
    this.productSku,
    this.productFinishingCode,
    this.productDimension,
    this.productThickness,
    this.claimedCount = 0,
    this.createdAt,
  });

  final String id;
  final String lotCode;
  final String manufacturerBusinessId;
  final String productId;
  final int points;
  final int quantity;
  final RewardQrStatus status;
  final DateTime? expiresAt;
  final String? notes;
  final String? productName;
  final String? productSku;
  final String? productFinishingCode;
  final String? productDimension;
  final String? productThickness;
  final int claimedCount;
  final DateTime? createdAt;

  bool get isExpired =>
      expiresAt != null && expiresAt!.isBefore(DateTime.now());

  String get formattedProductDisplayName => Product.formatDisplayTitle(
        name: productName ?? 'Product',
        productCode: productSku,
        finishingCode: productFinishingCode,
        dimension: productDimension,
        thickness: productThickness,
      );

  factory RewardQrLot.fromJson(Map<String, dynamic> json) {
    final productMap = json['products'] as Map<String, dynamic>?;
    return RewardQrLot(
      id: json['id'] as String,
      lotCode: json['lot_code'] as String? ?? '',
      manufacturerBusinessId: json['manufacturer_business_id'] as String,
      productId: json['product_id'] as String,
      points: (json['points'] as num?)?.toInt() ?? 0,
      quantity: (json['quantity'] as num?)?.toInt() ?? 0,
      status: RewardQrStatus.fromDb(json['status'] as String? ?? 'ACTIVE'),
      expiresAt: json['expires_at'] != null
          ? DateTime.tryParse(json['expires_at'] as String)
          : null,
      notes: json['notes'] as String?,
      productName: productMap?['name'] as String? ??
          json['product_name'] as String?,
      productSku: productMap?['sku'] as String? ??
          json['product_sku'] as String?,
      productFinishingCode: productMap?['finishing_code'] as String? ??
          json['product_finishing_code'] as String?,
      productDimension: productMap?['dimension'] as String? ??
          json['product_dimension'] as String?,
      productThickness: productMap?['thickness'] as String? ??
          json['product_thickness'] as String?,
      claimedCount: (json['claimed_count'] as num?)?.toInt() ?? 0,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'] as String)
          : null,
    );
  }

  @override
  List<Object?> get props => [
        id,
        lotCode,
        manufacturerBusinessId,
        productId,
        points,
        quantity,
        status,
        expiresAt,
        notes,
        productName,
        productSku,
        productFinishingCode,
        productDimension,
        productThickness,
        claimedCount,
        createdAt,
      ];
}

class RewardQrCode extends Equatable {
  const RewardQrCode({
    required this.id,
    required this.lotId,
    required this.manufacturerBusinessId,
    required this.productId,
    required this.token,
    required this.status,
    this.claimedByCarpenterId,
    this.claimedAt,
    this.createdAt,
  });

  final String id;
  final String lotId;
  final String manufacturerBusinessId;
  final String productId;
  final String token;
  final RewardQrStatus status;
  final String? claimedByCarpenterId;
  final DateTime? claimedAt;
  final DateTime? createdAt;

  bool get isClaimed => claimedByCarpenterId != null;

  String get qrUrl => 'https://go.goodscntrl.com/reward/$token';

  factory RewardQrCode.fromJson(Map<String, dynamic> json) {
    return RewardQrCode(
      id: json['id'] as String,
      lotId: json['lot_id'] as String,
      manufacturerBusinessId: json['manufacturer_business_id'] as String,
      productId: json['product_id'] as String,
      token: json['token'] as String? ?? '',
      status: RewardQrStatus.fromDb(json['status'] as String? ?? 'ACTIVE'),
      claimedByCarpenterId: json['claimed_by_carpenter_id'] as String?,
      claimedAt: json['claimed_at'] != null
          ? DateTime.tryParse(json['claimed_at'] as String)
          : null,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'] as String)
          : null,
    );
  }

  @override
  List<Object?> get props => [
        id,
        lotId,
        manufacturerBusinessId,
        productId,
        token,
        status,
        claimedByCarpenterId,
        claimedAt,
        createdAt,
      ];
}

class RewardClaim extends Equatable {
  const RewardClaim({
    required this.id,
    required this.qrCodeId,
    required this.lotId,
    required this.manufacturerBusinessId,
    required this.productId,
    required this.carpenterUserId,
    required this.points,
    required this.status,
    this.lotCode,
    this.productName,
    this.productSku,
    this.productFinishingCode,
    this.productDimension,
    this.productThickness,
    this.manufacturerName,
    this.carpenterName,
    this.carpenterMobile,
    this.qrToken,
    this.rejectionReason,
    this.reviewedAt,
    this.createdAt,
  });

  final String id;
  final String qrCodeId;
  final String lotId;
  final String manufacturerBusinessId;
  final String productId;
  final String carpenterUserId;
  final int points;
  final RewardClaimStatus status;
  final String? lotCode;
  final String? productName;
  final String? productSku;
  final String? productFinishingCode;
  final String? productDimension;
  final String? productThickness;
  final String? manufacturerName;
  final String? carpenterName;
  final String? carpenterMobile;
  final String? qrToken;
  final String? rejectionReason;
  final DateTime? reviewedAt;
  final DateTime? createdAt;

  String get formattedProductDisplayName => Product.formatDisplayTitle(
        name: productName ?? 'Product',
        productCode: productSku,
        finishingCode: productFinishingCode,
        dimension: productDimension,
        thickness: productThickness,
      );

  factory RewardClaim.fromJson(Map<String, dynamic> json) {
    final lotMap = json['reward_qr_lots'] as Map<String, dynamic>?;
    final productMap = json['products'] as Map<String, dynamic>?;
    final businessMap = json['businesses'] as Map<String, dynamic>?;
    final carpenterMap = json['profiles'] as Map<String, dynamic>?;
    final qrMap = json['reward_qr_codes'] as Map<String, dynamic>?;

    final firstName = carpenterMap?['first_name'] as String? ?? '';
    final lastName = carpenterMap?['last_name'] as String? ?? '';
    final fullName = '$firstName $lastName'.trim();

    return RewardClaim(
      id: json['id'] as String,
      qrCodeId: json['qr_code_id'] as String,
      lotId: json['lot_id'] as String,
      manufacturerBusinessId: json['manufacturer_business_id'] as String,
      productId: json['product_id'] as String,
      carpenterUserId: json['carpenter_user_id'] as String,
      points: (json['points'] as num?)?.toInt() ?? 0,
      status: RewardClaimStatus.fromDb(json['status'] as String? ?? 'APPROVED'),
      lotCode: lotMap?['lot_code'] as String?,
      productName: productMap?['name'] as String?,
      productSku: productMap?['sku'] as String?,
      productFinishingCode: productMap?['finishing_code'] as String?,
      productDimension: productMap?['dimension'] as String?,
      productThickness: productMap?['thickness'] as String?,
      manufacturerName: businessMap?['business_name'] as String?,
      carpenterName: fullName.isNotEmpty ? fullName : null,
      carpenterMobile: carpenterMap?['mobile'] as String?,
      qrToken: qrMap?['token'] as String?,
      rejectionReason: json['rejection_reason'] as String?,
      reviewedAt: json['reviewed_at'] != null
          ? DateTime.tryParse(json['reviewed_at'] as String)
          : null,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'] as String)
          : null,
    );
  }

  @override
  List<Object?> get props => [
        id,
        qrCodeId,
        lotId,
        manufacturerBusinessId,
        productId,
        carpenterUserId,
        points,
        status,
        lotCode,
        productName,
        productSku,
        productFinishingCode,
        productDimension,
        productThickness,
        manufacturerName,
        carpenterName,
        carpenterMobile,
        qrToken,
        rejectionReason,
        reviewedAt,
        createdAt,
      ];
}

class CarpenterRewardBalance extends Equatable {
  const CarpenterRewardBalance({
    required this.carpenterUserId,
    required this.manufacturerBusinessId,
    required this.availablePoints,
    required this.lifetimeEarnedPoints,
    required this.lifetimeRedeemedPoints,
    this.manufacturerName,
    this.config,
  });

  final String carpenterUserId;
  final String manufacturerBusinessId;
  final int availablePoints;
  final int lifetimeEarnedPoints;
  final int lifetimeRedeemedPoints;
  final String? manufacturerName;
  final RewardProgramConfig? config;

  double? get availableRupees => config?.pointsToRupees(availablePoints);
  double? get lifetimeEarnedRupees =>
      config?.pointsToRupees(lifetimeEarnedPoints);
  double? get lifetimeRedeemedRupees =>
      config?.pointsToRupees(lifetimeRedeemedPoints);

  bool get canRedeem =>
      config != null &&
      config!.isEnabled &&
      availablePoints >= config!.minRedeemPoints;

  factory CarpenterRewardBalance.fromJson(
    Map<String, dynamic> json, {
    RewardProgramConfig? config,
  }) {
    final businessMap = json['businesses'] as Map<String, dynamic>?;
    return CarpenterRewardBalance(
      carpenterUserId: json['carpenter_user_id'] as String,
      manufacturerBusinessId: json['manufacturer_business_id'] as String,
      availablePoints: (json['available_points'] as num?)?.toInt() ?? 0,
      lifetimeEarnedPoints:
          (json['lifetime_earned_points'] as num?)?.toInt() ?? 0,
      lifetimeRedeemedPoints:
          (json['lifetime_redeemed_points'] as num?)?.toInt() ?? 0,
      manufacturerName: businessMap?['business_name'] as String?,
      config: config,
    );
  }

  @override
  List<Object?> get props => [
        carpenterUserId,
        manufacturerBusinessId,
        availablePoints,
        lifetimeEarnedPoints,
        lifetimeRedeemedPoints,
        manufacturerName,
        config,
      ];
}

class RewardRedemption extends Equatable {
  const RewardRedemption({
    required this.id,
    required this.manufacturerBusinessId,
    required this.carpenterUserId,
    required this.points,
    required this.rupeesAmount,
    required this.status,
    this.notes,
    this.rejectionReason,
    this.manufacturerName,
    this.carpenterName,
    this.carpenterMobile,
    this.reviewedAt,
    this.createdAt,
  });

  final String id;
  final String manufacturerBusinessId;
  final String carpenterUserId;
  final int points;
  final double rupeesAmount;
  final RewardRedemptionStatus status;
  final String? notes;
  final String? rejectionReason;
  final String? manufacturerName;
  final String? carpenterName;
  final String? carpenterMobile;
  final DateTime? reviewedAt;
  final DateTime? createdAt;

  factory RewardRedemption.fromJson(Map<String, dynamic> json) {
    final businessMap = json['businesses'] as Map<String, dynamic>?;
    final carpenterMap = json['profiles'] as Map<String, dynamic>?;
    final firstName = carpenterMap?['first_name'] as String? ?? '';
    final lastName = carpenterMap?['last_name'] as String? ?? '';
    final fullName = '$firstName $lastName'.trim();

    return RewardRedemption(
      id: json['id'] as String,
      manufacturerBusinessId: json['manufacturer_business_id'] as String,
      carpenterUserId: json['carpenter_user_id'] as String,
      points: (json['points'] as num?)?.toInt() ?? 0,
      rupeesAmount: (json['rupees_amount'] as num?)?.toDouble() ?? 0,
      status: RewardRedemptionStatus.fromDb(
        json['status'] as String? ?? 'PENDING',
      ),
      notes: json['notes'] as String?,
      rejectionReason: json['rejection_reason'] as String?,
      manufacturerName: businessMap?['business_name'] as String?,
      carpenterName: fullName.isNotEmpty ? fullName : null,
      carpenterMobile: carpenterMap?['mobile'] as String?,
      reviewedAt: json['reviewed_at'] != null
          ? DateTime.tryParse(json['reviewed_at'] as String)
          : null,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'] as String)
          : null,
    );
  }

  @override
  List<Object?> get props => [
        id,
        manufacturerBusinessId,
        carpenterUserId,
        points,
        rupeesAmount,
        status,
        notes,
        rejectionReason,
        manufacturerName,
        carpenterName,
        carpenterMobile,
        reviewedAt,
        createdAt,
      ];
}

class RewardScanResult extends Equatable {
  const RewardScanResult({
    required this.claimId,
    required this.status,
    required this.points,
    required this.lotCode,
    required this.productId,
    required this.productName,
    required this.manufacturerBusinessId,
    required this.manufacturerName,
    required this.availablePoints,
  });

  final String claimId;
  final RewardClaimStatus status;
  final int points;
  final String lotCode;
  final String productId;
  final String productName;
  final String manufacturerBusinessId;
  final String manufacturerName;
  final int availablePoints;

  bool get isApproved => status == RewardClaimStatus.approved;

  factory RewardScanResult.fromJson(Map<String, dynamic> json) {
    return RewardScanResult(
      claimId: json['claim_id'] as String,
      status: RewardClaimStatus.fromDb(json['status'] as String? ?? 'APPROVED'),
      points: (json['points'] as num?)?.toInt() ?? 0,
      lotCode: json['lot_code'] as String? ?? '',
      productId: json['product_id'] as String,
      productName: json['product_name'] as String? ?? 'Product',
      manufacturerBusinessId: json['manufacturer_business_id'] as String,
      manufacturerName: json['manufacturer_name'] as String? ?? 'Manufacturer',
      availablePoints: (json['available_points'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  List<Object?> get props => [
        claimId,
        status,
        points,
        lotCode,
        productId,
        productName,
        manufacturerBusinessId,
        manufacturerName,
        availablePoints,
      ];
}

class RewardQrInvestigationResult extends Equatable {
  const RewardQrInvestigationResult({
    required this.qrCodeId,
    required this.token,
    required this.qrStatus,
    required this.lotId,
    required this.lotCode,
    required this.lotPoints,
    required this.lotStatus,
    required this.productId,
    required this.productName,
    this.productSku,
    this.productFinishingCode,
    this.productDimension,
    this.productThickness,
    this.lotExpiresAt,
    this.claimedAt,
    this.claimId,
    this.claimStatus,
    this.claimPoints,
    this.claimCreatedAt,
    this.carpenterProfile,
    this.carpenterAvailablePoints = 0,
    this.carpenterLifetimeEarnedPoints = 0,
    this.carpenterLifetimeRedeemedPoints = 0,
  });

  final String qrCodeId;
  final String token;
  final RewardQrStatus qrStatus;
  final DateTime? claimedAt;
  final String lotId;
  final String lotCode;
  final int lotPoints;
  final RewardQrStatus lotStatus;
  final DateTime? lotExpiresAt;
  final String productId;
  final String productName;
  final String? productSku;
  final String? productFinishingCode;
  final String? productDimension;
  final String? productThickness;
  final String? claimId;
  final RewardClaimStatus? claimStatus;
  final int? claimPoints;
  final DateTime? claimCreatedAt;
  final UserProfile? carpenterProfile;
  final int carpenterAvailablePoints;
  final int carpenterLifetimeEarnedPoints;
  final int carpenterLifetimeRedeemedPoints;

  bool get isClaimed => carpenterProfile != null || claimedAt != null;

  String get formattedProductDisplayName => Product.formatDisplayTitle(
        name: productName,
        productCode: productSku,
        finishingCode: productFinishingCode,
        dimension: productDimension,
        thickness: productThickness,
      );

  factory RewardQrInvestigationResult.fromJson(Map<String, dynamic> json) {
    final carpMap = json['carpenter'] != null
        ? Map<String, dynamic>.from(json['carpenter'] as Map)
        : null;
    final rawClaimStatus = json['claim_status'] as String?;

    return RewardQrInvestigationResult(
      qrCodeId: json['qr_code_id'] as String,
      token: json['token'] as String? ?? '',
      qrStatus: RewardQrStatus.fromDb(json['qr_status'] as String? ?? 'ACTIVE'),
      claimedAt: json['claimed_at'] != null
          ? DateTime.tryParse(json['claimed_at'] as String)
          : null,
      lotId: json['lot_id'] as String,
      lotCode: json['lot_code'] as String? ?? '',
      lotPoints: (json['lot_points'] as num?)?.toInt() ?? 0,
      lotStatus:
          RewardQrStatus.fromDb(json['lot_status'] as String? ?? 'ACTIVE'),
      lotExpiresAt: json['lot_expires_at'] != null
          ? DateTime.tryParse(json['lot_expires_at'] as String)
          : null,
      productId: json['product_id'] as String,
      productName: json['product_name'] as String? ?? 'Product',
      productSku: json['product_sku'] as String?,
      productFinishingCode: json['product_finishing_code'] as String?,
      productDimension: json['product_dimension'] as String?,
      productThickness: json['product_thickness'] as String?,
      claimId: json['claim_id'] as String?,
      claimStatus: rawClaimStatus != null
          ? RewardClaimStatus.fromDb(rawClaimStatus)
          : null,
      claimPoints: (json['claim_points'] as num?)?.toInt(),
      claimCreatedAt: json['claim_created_at'] != null
          ? DateTime.tryParse(json['claim_created_at'] as String)
          : null,
      carpenterProfile:
          carpMap != null ? UserProfile.fromJson(carpMap) : null,
      carpenterAvailablePoints:
          (carpMap?['available_points'] as num?)?.toInt() ?? 0,
      carpenterLifetimeEarnedPoints:
          (carpMap?['lifetime_earned_points'] as num?)?.toInt() ?? 0,
      carpenterLifetimeRedeemedPoints:
          (carpMap?['lifetime_redeemed_points'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  List<Object?> get props => [
        qrCodeId,
        token,
        qrStatus,
        claimedAt,
        lotId,
        lotCode,
        lotPoints,
        lotStatus,
        lotExpiresAt,
        productId,
        productName,
        productSku,
        productFinishingCode,
        productDimension,
        productThickness,
        claimId,
        claimStatus,
        claimPoints,
        claimCreatedAt,
        carpenterProfile,
        carpenterAvailablePoints,
        carpenterLifetimeEarnedPoints,
        carpenterLifetimeRedeemedPoints,
      ];
}

class CarpenterManufacturerRewardSummary extends Equatable {
  const CarpenterManufacturerRewardSummary({
    required this.availablePoints,
    required this.lifetimeEarnedPoints,
    required this.lifetimeRedeemedPoints,
    required this.paidRedemptionsRupees,
    required this.pendingRedemptionsRupees,
    required this.claimsCount,
    required this.redemptionsCount,
  });

  final int availablePoints;
  final int lifetimeEarnedPoints;
  final int lifetimeRedeemedPoints;
  final double paidRedemptionsRupees;
  final double pendingRedemptionsRupees;
  final int claimsCount;
  final int redemptionsCount;

  bool get hasAnyActivity =>
      lifetimeEarnedPoints > 0 || claimsCount > 0 || redemptionsCount > 0;

  factory CarpenterManufacturerRewardSummary.fromJson(
    Map<String, dynamic> json,
  ) {
    return CarpenterManufacturerRewardSummary(
      availablePoints: (json['available_points'] as num?)?.toInt() ?? 0,
      lifetimeEarnedPoints:
          (json['lifetime_earned_points'] as num?)?.toInt() ?? 0,
      lifetimeRedeemedPoints:
          (json['lifetime_redeemed_points'] as num?)?.toInt() ?? 0,
      paidRedemptionsRupees:
          (json['paid_redemptions_rupees'] as num?)?.toDouble() ?? 0,
      pendingRedemptionsRupees:
          (json['pending_redemptions_rupees'] as num?)?.toDouble() ?? 0,
      claimsCount: (json['claims_count'] as num?)?.toInt() ?? 0,
      redemptionsCount: (json['redemptions_count'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  List<Object?> get props => [
        availablePoints,
        lifetimeEarnedPoints,
        lifetimeRedeemedPoints,
        paidRedemptionsRupees,
        pendingRedemptionsRupees,
        claimsCount,
        redemptionsCount,
      ];
}
