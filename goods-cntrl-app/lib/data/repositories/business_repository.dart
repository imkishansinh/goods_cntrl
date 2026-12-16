import 'dart:typed_data';

import '../../core/pagination/paginated_result.dart';
import '../../domain/enums/app_enums.dart';
import '../../domain/models/business.dart';
import '../../domain/models/user_profile.dart';
import '../services/supabase_business_service.dart';

class BusinessRepository {
  BusinessRepository(this._service);

  final SupabaseBusinessService _service;

  Future<InviteValidationResult?> validateInviteCode(String code) async {
    final json = await _service.validateInviteCode(code);
    return json == null ? null : InviteValidationResult.fromJson(json);
  }

  Future<String> connectBusinessByCode(String code) =>
      _service.connectBusinessByCode(code);

  Future<List<ManufacturerDistributorConnection>> getDistributorConnectionsForManufacturer(
    String manufacturerBusinessId,
  ) async {
    final rows = await _service.fetchDistributorConnectionsForManufacturer(manufacturerBusinessId);
    return rows.map(ManufacturerDistributorConnection.fromJson).toList();
  }

  Future<void> updateDistributorConnectionStatus({
    required String connectionId,
    required AccessStatus status,
    required String approvedByUserId,
  }) =>
      _service.updateDistributorConnectionStatus(
        connectionId: connectionId,
        status: status,
        approvedByUserId: approvedByUserId,
      );

  Future<void> updateBusinessKycPolicy({
    required String businessId,
    required KycPolicy policy,
  }) =>
      _service.updateBusinessKycPolicy(
        businessId: businessId,
        policy: policy,
      );

  Future<PaginatedResult<NetworkMemberItem>> getNetworkMembersForManufacturer({
    required String manufacturerBusinessId,
    required bool includeDistributors,
    required bool includeCarpenters,
    String? searchQuery,
    int page = 0,
    int pageSize = PaginatedResult.defaultPageSize,
  }) async {
    final rows = await _service.fetchManufacturerNetworkMembers(
      manufacturerBusinessId: manufacturerBusinessId,
      includeDistributors: includeDistributors,
      includeCarpenters: includeCarpenters,
      searchQuery: searchQuery,
      page: page,
      pageSize: pageSize,
    );

    final items = rows.map((row) {
      final profile = UserProfile(
        id: row['user_id'] as String,
        firstName: row['first_name'] as String? ?? '',
        lastName: row['last_name'] as String? ?? '',
        nickName: row['nick_name'] as String?,
        gender: GenderType.fromDb(row['gender'] as String? ?? 'MALE'),
        mobile: row['mobile'] as String? ?? '',
        email: row['email'] as String?,
        address: row['address'] as String?,
        pincode: row['pincode'] as String?,
        photoUrl: row['photo_url'] as String?,
        userType: UserType.fromDb(row['user_type'] as String? ?? 'CARPENTER'),
        userStatus: UserStatus.fromDb(row['user_status'] as String? ?? 'ACTIVE'),
        createdAt: row['profile_created_at'] != null
            ? DateTime.tryParse(row['profile_created_at'] as String)
            : null,
      );

      final businessId = row['business_id'] as String?;
      final business = businessId == null
          ? null
          : Business(
              id: businessId,
              businessName: row['business_name'] as String? ?? '',
              businessType: BusinessType.fromDb(
                row['business_type'] as String? ?? 'DISTRIBUTOR',
              ),
              status: BusinessStatus.fromDb(
                row['business_status'] as String? ?? 'ACTIVE',
              ),
              uniqueCode: row['business_unique_code'] as String? ?? '',
              address: row['business_address'] as String?,
              pincode: row['business_pincode'] as String?,
            );

      final connectionId = row['connection_id'] as String?;
      final connection = (connectionId == null || businessId == null)
          ? null
          : ManufacturerDistributorConnection(
              id: connectionId,
              manufacturerBusinessId: manufacturerBusinessId,
              distributorBusinessId: businessId,
              status: AccessStatus.fromDb(
                row['connection_status'] as String? ?? 'PENDING',
              ),
              distributorBusiness: business,
            );

      return NetworkMemberItem(
        profile: profile,
        business: business,
        connection: connection,
      );
    }).toList();

    return PaginatedResult.fromFetchedRows(
      items,
      page: page,
      pageSize: pageSize,
    );
  }

  Future<String> uploadMemberProfilePhoto({
    required String userId,
    required Uint8List bytes,
    required String fileExtension,
  }) =>
      _service.uploadMemberProfilePhoto(
        userId: userId,
        bytes: bytes,
        fileExtension: fileExtension,
      );

  Future<void> updateUserProfile({
    required String userId,
    required String firstName,
    required String lastName,
    required String mobile,
    required String address,
    required String pincode,
    String? nickName,
    String? photoUrl,
    bool updatePhoto = false,
  }) =>
      _service.updateUserProfile(
        userId: userId,
        firstName: firstName,
        lastName: lastName,
        mobile: mobile,
        address: address,
        pincode: pincode,
        nickName: nickName,
        photoUrl: photoUrl,
        updatePhoto: updatePhoto,
      );

  Future<List<ManufacturerDistributorConnection>> getManufacturerConnectionsForDistributor(
    String distributorBusinessId,
  ) async {
    final rows = await _service.fetchManufacturerConnectionsForDistributor(distributorBusinessId);
    return rows.map(ManufacturerDistributorConnection.fromJson).toList();
  }

  Future<List<UserProfile>> getInvitedCarpentersForDistributor(
    String distributorBusinessId,
  ) async {
    final rows = await _service.fetchInvitedCarpentersForDistributor(distributorBusinessId);
    return rows.map(UserProfile.fromJson).toList();
  }

  Future<List<UserProfile>> searchInvitedCarpentersForDistributor({
    required String distributorBusinessId,
    String? searchQuery,
    int limit = 20,
  }) async {
    final rows = await _service.searchInvitedCarpentersForDistributor(
      distributorBusinessId: distributorBusinessId,
      searchQuery: searchQuery,
      limit: limit,
    );
    return rows.map(UserProfile.fromJson).toList();
  }

  Future<PaginatedResult<OrderingCarpenterSummary>>
      getOrderingCarpentersForDistributor(
    String distributorBusinessId, {
    int page = 0,
    int pageSize = PaginatedResult.defaultPageSize,
  }) async {
    final rows = await _service.fetchOrderingCarpentersForDistributor(
      distributorBusinessId,
      page: page,
      pageSize: pageSize,
    );
    return PaginatedResult.fromFetchedRows(
      rows.map(OrderingCarpenterSummary.fromJson).toList(),
      page: page,
      pageSize: pageSize,
    );
  }

  Future<List<Business>> getConnectedDistributorsForCarpenter(
    String carpenterUserId,
  ) async {
    final rows = await _service.fetchConnectedDistributorsForCarpenter(carpenterUserId);
    return rows.map(Business.fromJson).toList();
  }

  Future<int> getActiveManufacturerCountForDistributor(
    String distributorBusinessId,
  ) async {
    final connections = await getManufacturerConnectionsForDistributor(
      distributorBusinessId,
    );
    return connections
        .where((c) => c.status == AccessStatus.active)
        .map((c) => c.manufacturerBusinessId)
        .toSet()
        .length;
  }

  Future<({int distributorCount, int manufacturerCount})>
      getSubscriptionCountsForCarpenter(
    String carpenterUserId,
  ) async {
    final distributors = await getConnectedDistributorsForCarpenter(
      carpenterUserId,
    );
    final distIds = distributors.map((d) => d.id).toList();
    final manufacturerIds = await _service
        .fetchActiveManufacturerIdsForDistributors(distIds);
    return (
      distributorCount: distIds.toSet().length,
      manufacturerCount: manufacturerIds.length,
    );
  }
}
