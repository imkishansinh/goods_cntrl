import '../../core/pagination/paginated_result.dart';
import '../../domain/models/reward.dart';
import '../services/supabase_reward_service.dart';

class RewardRepository {
  RewardRepository(this._service);

  final SupabaseRewardService _service;

  Future<RewardProgramConfig?> getManufacturerConfig(String businessId) async {
    final json = await _service.getManufacturerRewardConfig(businessId);
    if (json == null) return null;
    return RewardProgramConfig.fromJson(json);
  }

  Future<RewardProgramConfig> updateManufacturerConfig({
    required String businessId,
    required bool isEnabled,
    required int minRedeemPoints,
    required int maxRedeemPoints,
    required double rupeesPerPoint,
  }) async {
    final json = await _service.upsertManufacturerRewardConfig(
      businessId: businessId,
      isEnabled: isEnabled,
      minRedeemPoints: minRedeemPoints,
      maxRedeemPoints: maxRedeemPoints,
      rupeesPerPoint: rupeesPerPoint,
    );
    return RewardProgramConfig.fromJson(json);
  }

  Future<RewardQrLot> generateQrLot({
    required String businessId,
    required String productId,
    required int quantity,
    int? points,
    DateTime? expiresAt,
    String? notes,
  }) async {
    final json = await _service.generateQrLot(
      businessId: businessId,
      productId: productId,
      quantity: quantity,
      points: points,
      expiresAt: expiresAt,
      notes: notes,
    );
    return RewardQrLot.fromJson(json);
  }

  Future<void> revokeLot({
    required String businessId,
    required String lotId,
  }) =>
      _service.revokeQrTarget(businessId: businessId, lotId: lotId);

  Future<void> revokeQrCode({
    required String businessId,
    required String qrCodeId,
  }) =>
      _service.revokeQrTarget(businessId: businessId, qrCodeId: qrCodeId);

  Future<PaginatedResult<RewardQrLot>> getManufacturerLotsPage({
    required String businessId,
    int page = 0,
    int pageSize = PaginatedResult.defaultPageSize,
  }) async {
    final rows = await _service.fetchManufacturerLots(
      businessId: businessId,
      page: page,
      pageSize: pageSize,
    );
    return PaginatedResult.fromFetchedRows(
      rows.map(RewardQrLot.fromJson).toList(),
      page: page,
      pageSize: pageSize,
    );
  }

  Future<PaginatedResult<RewardQrCode>> getLotQrCodesPage({
    required String lotId,
    int page = 0,
    int pageSize = 50,
  }) async {
    final rows = await _service.fetchLotQrCodes(
      lotId: lotId,
      page: page,
      pageSize: pageSize,
    );
    return PaginatedResult.fromFetchedRows(
      rows.map(RewardQrCode.fromJson).toList(),
      page: page,
      pageSize: pageSize,
    );
  }

  Future<List<RewardQrCode>> getAllLotQrCodesForExport(String lotId) async {
    final rows = await _service.fetchAllLotQrCodesForExport(lotId: lotId);
    return rows.map(RewardQrCode.fromJson).toList();
  }

  Future<PaginatedResult<RewardClaim>> getManufacturerClaimsPage({
    required String businessId,
    String? carpenterUserId,
    RewardClaimStatus? status,
    int page = 0,
    int pageSize = PaginatedResult.defaultPageSize,
  }) async {
    final rows = await _service.fetchManufacturerClaims(
      businessId: businessId,
      carpenterUserId: carpenterUserId,
      status: status?.dbValue,
      page: page,
      pageSize: pageSize,
    );
    return PaginatedResult.fromFetchedRows(
      rows.map(RewardClaim.fromJson).toList(),
      page: page,
      pageSize: pageSize,
    );
  }

  Future<PaginatedResult<RewardRedemption>> getManufacturerRedemptionsPage({
    required String businessId,
    String? carpenterUserId,
    RewardRedemptionStatus? status,
    int page = 0,
    int pageSize = PaginatedResult.defaultPageSize,
  }) async {
    final rows = await _service.fetchManufacturerRedemptions(
      businessId: businessId,
      carpenterUserId: carpenterUserId,
      status: status?.dbValue,
      page: page,
      pageSize: pageSize,
    );
    return PaginatedResult.fromFetchedRows(
      rows.map(RewardRedemption.fromJson).toList(),
      page: page,
      pageSize: pageSize,
    );
  }

  Future<List<RewardQrInvestigationResult>> investigateRewardQr({
    required String businessId,
    required String query,
  }) async {
    final rows = await _service.investigateRewardQr(
      businessId: businessId,
      query: query,
    );
    return rows.map(RewardQrInvestigationResult.fromJson).toList();
  }

  Future<CarpenterManufacturerRewardSummary>
      getManufacturerCarpenterRewardSummary({
    required String businessId,
    required String carpenterUserId,
  }) async {
    final json = await _service.getManufacturerCarpenterRewardSummary(
      businessId: businessId,
      carpenterUserId: carpenterUserId,
    );
    return CarpenterManufacturerRewardSummary.fromJson(json);
  }

  Future<RewardClaim> reviewClaim({
    required String claimId,
    required bool approve,
    String? reason,
  }) async {
    final json = await _service.reviewClaim(
      claimId: claimId,
      approve: approve,
      reason: reason,
    );
    return RewardClaim.fromJson(json);
  }

  Future<RewardRedemption> reviewRedemption({
    required String redemptionId,
    required RewardRedemptionStatus status,
    String? reason,
  }) async {
    final json = await _service.reviewRedemption(
      redemptionId: redemptionId,
      status: status.dbValue,
      reason: reason,
    );
    return RewardRedemption.fromJson(json);
  }

  Future<RewardScanResult> claimRewardQr(String token) async {
    final json = await _service.claimRewardQr(token);
    return RewardScanResult.fromJson(json);
  }

  Future<List<CarpenterRewardBalance>> getCarpenterBalances() async {
    final results = await Future.wait([
      _service.fetchCarpenterBalances(),
      _service.fetchEnabledConfigsForCarpenters(),
    ]);
    final balanceRows = results[0];
    final configRows = results[1];
    final configMap = <String, RewardProgramConfig>{
      for (final row in configRows)
        row['manufacturer_business_id'] as String:
            RewardProgramConfig.fromJson(row),
    };
    return balanceRows
        .map(
          (row) => CarpenterRewardBalance.fromJson(
            row,
            config: configMap[row['manufacturer_business_id'] as String],
          ),
        )
        .toList();
  }

  Future<PaginatedResult<RewardClaim>> getCarpenterClaimsPage({
    int page = 0,
    int pageSize = PaginatedResult.defaultPageSize,
  }) async {
    final rows = await _service.fetchCarpenterClaims(
      page: page,
      pageSize: pageSize,
    );
    return PaginatedResult.fromFetchedRows(
      rows.map(RewardClaim.fromJson).toList(),
      page: page,
      pageSize: pageSize,
    );
  }

  Future<PaginatedResult<RewardRedemption>> getCarpenterRedemptionsPage({
    int page = 0,
    int pageSize = PaginatedResult.defaultPageSize,
  }) async {
    final rows = await _service.fetchCarpenterRedemptions(
      page: page,
      pageSize: pageSize,
    );
    return PaginatedResult.fromFetchedRows(
      rows.map(RewardRedemption.fromJson).toList(),
      page: page,
      pageSize: pageSize,
    );
  }

  Future<RewardRedemption> requestRedemption({
    required String manufacturerBusinessId,
    required int points,
    String? notes,
  }) async {
    final json = await _service.requestRedemption(
      manufacturerBusinessId: manufacturerBusinessId,
      points: points,
      notes: notes,
    );
    return RewardRedemption.fromJson(json);
  }
}
