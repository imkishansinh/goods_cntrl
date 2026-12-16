import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/errors/failures.dart';
import '../../domain/enums/app_enums.dart';

class SupabaseKycService {
  SupabaseKycService(this._client);

  final SupabaseClient _client;
  static const _bucket = 'kyc-documents';

  String _requireUserId() {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) throw const AppFailure('Not authenticated');
    return uid;
  }

  Future<Map<String, dynamic>?> fetchMyKycContext() async {
    try {
      final res = await _client.rpc('get_my_kyc_context');
      final list = List<Map<String, dynamic>>.from(res as List);
      return list.isEmpty ? null : list.first;
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  Future<Map<String, dynamic>?> fetchUserKyc(String userId) async {
    try {
      final res = await _client
          .from('user_kyc')
          .select()
          .eq('user_id', userId)
          .maybeSingle();
      return res;
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  Future<String> _uploadFile({
    required String path,
    required Uint8List bytes,
    required String contentType,
  }) async {
    try {
      await _client.storage.from(_bucket).uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(
              contentType: contentType,
              upsert: true,
              cacheControl: '3600',
            ),
          );
      return path;
    } on StorageException catch (e) {
      throw AppFailure(e.message);
    } catch (e) {
      throw AppFailure('Failed to upload KYC document: $e');
    }
  }

  String _imageExt(String rawExt) {
    final lower = rawExt.toLowerCase();
    if (lower == 'png' || lower == 'webp') return lower;
    return 'jpg';
  }

  String _imageMime(String ext) => switch (ext) {
        'png' => 'image/png',
        'webp' => 'image/webp',
        _ => 'image/jpeg',
      };

  Future<void> submitAadhaarImages({
    required String aadhaarNumber,
    Uint8List? frontBytes,
    String? frontExt,
    String? existingFrontPath,
    Uint8List? backBytes,
    String? backExt,
    String? existingBackPath,
  }) async {
    final uid = _requireUserId();

    String? frontPath = existingFrontPath;
    if (frontBytes != null) {
      final fExt = _imageExt(frontExt ?? 'jpg');
      frontPath = await _uploadFile(
        path: '$uid/aadhaar_front.$fExt',
        bytes: frontBytes,
        contentType: _imageMime(fExt),
      );
    }

    String? backPath = existingBackPath;
    if (backBytes != null) {
      final bExt = _imageExt(backExt ?? 'jpg');
      backPath = await _uploadFile(
        path: '$uid/aadhaar_back.$bExt',
        bytes: backBytes,
        contentType: _imageMime(bExt),
      );
    }

    if (frontPath == null || backPath == null) {
      throw const AppFailure('Both Front and Back Aadhaar photos are required.');
    }

    final now = DateTime.now().toUtc().toIso8601String();
    try {
      await _client.from('user_kyc').upsert({
        'user_id': uid,
        'aadhaar_number': aadhaarNumber.replaceAll(RegExp(r'\D'), ''),
        'document_type': KycDocumentType.aadhaarImage.dbValue,
        'front_storage_path': frontPath,
        'back_storage_path': backPath,
        'pdf_storage_path': null,
        'consent_accepted_at': now,
        'status': KycStatus.submitted.dbValue,
        'rejection_reason': null,
        'submitted_at': now,
        'reviewed_by': null,
        'reviewed_at': null,
      });
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  Future<void> submitAadhaarPdf({
    required String aadhaarNumber,
    Uint8List? pdfBytes,
    String? existingPdfPath,
  }) async {
    final uid = _requireUserId();

    String? pdfPath = existingPdfPath;
    if (pdfBytes != null) {
      pdfPath = await _uploadFile(
        path: '$uid/aadhaar.pdf',
        bytes: pdfBytes,
        contentType: 'application/pdf',
      );
    }

    if (pdfPath == null) {
      throw const AppFailure('Please select an Aadhaar PDF file.');
    }

    final now = DateTime.now().toUtc().toIso8601String();
    try {
      await _client.from('user_kyc').upsert({
        'user_id': uid,
        'aadhaar_number': aadhaarNumber.replaceAll(RegExp(r'\D'), ''),
        'document_type': KycDocumentType.aadhaarPdf.dbValue,
        'front_storage_path': null,
        'back_storage_path': null,
        'pdf_storage_path': pdfPath,
        'consent_accepted_at': now,
        'status': KycStatus.submitted.dbValue,
        'rejection_reason': null,
        'submitted_at': now,
        'reviewed_by': null,
        'reviewed_at': null,
      });
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }

  Future<String> createSignedDocumentUrl(
    String storagePath, {
    int expiresInSeconds = 300,
  }) async {
    try {
      return await _client.storage
          .from(_bucket)
          .createSignedUrl(storagePath, expiresInSeconds);
    } on StorageException catch (e) {
      throw AppFailure(e.message);
    } catch (e) {
      throw AppFailure('Could not load KYC document: $e');
    }
  }

  Future<void> reviewUserKyc({
    required String userId,
    required KycStatus status,
    String? rejectionReason,
  }) async {
    final reviewerId = _requireUserId();
    try {
      await _client.from('user_kyc').update({
        'status': status.dbValue,
        'rejection_reason': status == KycStatus.rejected
            ? (rejectionReason?.trim().isNotEmpty == true
                ? rejectionReason!.trim()
                : 'Please re-upload a clear Aadhaar document.')
            : null,
        'reviewed_by': reviewerId,
        'reviewed_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('user_id', userId);
    } on PostgrestException catch (e) {
      throw AppFailure(e.message, code: e.code);
    }
  }
}
