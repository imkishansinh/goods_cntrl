import 'package:equatable/equatable.dart';

import '../enums/app_enums.dart';

class UserKycModel extends Equatable {
  const UserKycModel({
    required this.userId,
    required this.aadhaarNumber,
    required this.documentType,
    required this.status,
    required this.submittedAt,
    required this.consentAcceptedAt,
    this.frontStoragePath,
    this.backStoragePath,
    this.pdfStoragePath,
    this.rejectionReason,
    this.reviewedBy,
    this.reviewedAt,
  });

  final String userId;
  final String aadhaarNumber;
  final KycDocumentType documentType;
  final String? frontStoragePath;
  final String? backStoragePath;
  final String? pdfStoragePath;
  final DateTime consentAcceptedAt;
  final KycStatus status;
  final String? rejectionReason;
  final DateTime submittedAt;
  final String? reviewedBy;
  final DateTime? reviewedAt;

  String get maskedAadhaar {
    final digits = aadhaarNumber.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 4) return aadhaarNumber;
    return 'XXXX XXXX ${digits.substring(digits.length - 4)}';
  }

  String get formattedAadhaar {
    final digits = aadhaarNumber.replaceAll(RegExp(r'\D'), '');
    if (digits.length != 12) return aadhaarNumber;
    return '${digits.substring(0, 4)} ${digits.substring(4, 8)} ${digits.substring(8, 12)}';
  }

  factory UserKycModel.fromJson(Map<String, dynamic> json) {
    return UserKycModel(
      userId: json['user_id'] as String,
      aadhaarNumber: json['aadhaar_number'] as String? ?? '',
      documentType: KycDocumentType.fromDb(
        json['document_type'] as String? ?? 'AADHAAR_IMAGE',
      ),
      frontStoragePath: json['front_storage_path'] as String?,
      backStoragePath: json['back_storage_path'] as String?,
      pdfStoragePath: json['pdf_storage_path'] as String?,
      consentAcceptedAt:
          DateTime.tryParse(json['consent_accepted_at'] as String? ?? '') ??
          DateTime.now(),
      status: KycStatus.fromDb(json['status'] as String? ?? 'SUBMITTED'),
      rejectionReason: json['rejection_reason'] as String?,
      submittedAt:
          DateTime.tryParse(json['submitted_at'] as String? ?? '') ??
          DateTime.now(),
      reviewedBy: json['reviewed_by'] as String?,
      reviewedAt: json['reviewed_at'] != null
          ? DateTime.tryParse(json['reviewed_at'] as String)
          : null,
    );
  }

  @override
  List<Object?> get props => [
        userId,
        aadhaarNumber,
        documentType,
        frontStoragePath,
        backStoragePath,
        pdfStoragePath,
        consentAcceptedAt,
        status,
        rejectionReason,
        submittedAt,
        reviewedBy,
        reviewedAt,
      ];
}

class KycContext extends Equatable {
  const KycContext({
    this.effectivePolicy = KycPolicy.disabled,
    this.kyc,
  });

  final KycPolicy effectivePolicy;
  final UserKycModel? kyc;

  bool get isVerified => kyc?.status == KycStatus.verified;
  bool get isSubmitted => kyc?.status == KycStatus.submitted;
  bool get isRejected => kyc?.status == KycStatus.rejected;
  bool get isNotSubmitted => kyc == null;

  /// Under MANDATORY policy, operational actions remain blocked until Manufacturer manually verifies.
  bool get isActionBlocked =>
      effectivePolicy == KycPolicy.mandatory && !isVerified;

  /// Show Home screen nudge whenever KYC is enabled and not yet verified.
  bool get shouldShowNudge {
    if (effectivePolicy == KycPolicy.disabled) return false;
    if (isVerified) return false;
    // Under OPTIONAL, show nudge if not submitted or rejected; under MANDATORY, also show while pending verification.
    if (effectivePolicy == KycPolicy.optional && isSubmitted) return false;
    return true;
  }

  factory KycContext.fromRpcRow(Map<String, dynamic> row) {
    final policy = KycPolicy.fromDb(
      row['effective_kyc_policy'] as String? ?? 'DISABLED',
    );
    final userId = row['user_id'] as String?;
    return KycContext(
      effectivePolicy: policy,
      kyc: userId != null ? UserKycModel.fromJson(row) : null,
    );
  }

  @override
  List<Object?> get props => [effectivePolicy, kyc];
}
