import 'dart:typed_data';

import '../../domain/enums/app_enums.dart';
import '../../domain/models/kyc.dart';
import '../services/supabase_kyc_service.dart';

class KycRepository {
  KycRepository(this._service);

  final SupabaseKycService _service;

  Future<KycContext> getMyKycContext() async {
    final row = await _service.fetchMyKycContext();
    return row == null ? const KycContext() : KycContext.fromRpcRow(row);
  }

  Future<UserKycModel?> getUserKyc(String userId) async {
    final row = await _service.fetchUserKyc(userId);
    return row == null ? null : UserKycModel.fromJson(row);
  }

  Future<void> submitAadhaarImages({
    required String aadhaarNumber,
    Uint8List? frontBytes,
    String? frontExt,
    String? existingFrontPath,
    Uint8List? backBytes,
    String? backExt,
    String? existingBackPath,
  }) =>
      _service.submitAadhaarImages(
        aadhaarNumber: aadhaarNumber,
        frontBytes: frontBytes,
        frontExt: frontExt,
        existingFrontPath: existingFrontPath,
        backBytes: backBytes,
        backExt: backExt,
        existingBackPath: existingBackPath,
      );

  Future<void> submitAadhaarPdf({
    required String aadhaarNumber,
    Uint8List? pdfBytes,
    String? existingPdfPath,
  }) =>
      _service.submitAadhaarPdf(
        aadhaarNumber: aadhaarNumber,
        pdfBytes: pdfBytes,
        existingPdfPath: existingPdfPath,
      );

  Future<String> createSignedDocumentUrl(String storagePath) =>
      _service.createSignedDocumentUrl(storagePath);

  Future<void> reviewUserKyc({
    required String userId,
    required KycStatus status,
    String? rejectionReason,
  }) =>
      _service.reviewUserKyc(
        userId: userId,
        status: status,
        rejectionReason: rejectionReason,
      );
}
