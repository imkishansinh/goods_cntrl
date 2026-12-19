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

  Future<Business> updateBusinessDetails({
    required String businessId,
    required String businessName,
    required String address,
    required String pincode,
    required String shortCode,
    required String gstNumber,
    double? latitude,
    double? longitude,
    String? visitingCardFrontPath,
    String? visitingCardBackPath,
  }) async {
    final json = await _service.updateBusinessDetails(
      businessId: businessId,
      businessName: businessName,
      address: address,
      pincode: pincode,
      shortCode: shortCode,
      gstNumber: gstNumber,
      latitude: latitude,
      longitude: longitude,
      visitingCardFrontPath: visitingCardFrontPath,
      visitingCardBackPath: visitingCardBackPath,
    );
    return Business.fromJson(json);
  }

  Future<List<ManufacturerDistributorConnection>>
      getDistributorConnectionsForManufacturer(
    String manufacturerBusinessId,
  ) async {
    final rows = await _service.fetchDistributorConnectionsForManufacturer(
      manufacturerBusinessId,
    );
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

  Future<void> updateDealerConnectionStatus({
    required String connectionId,
    required AccessStatus status,
    required String approvedByUserId,
  }) =>
      _service.updateDealerConnectionStatus(
        connectionId: connectionId,
        status: status,
        approvedByUserId: approvedByUserId,
      );

  Future<List<DistributorDealerConnection>>
      getDistributorConnectionsForDealer(
    String dealerBusinessId,
  ) async {
    final rows =
        await _service.fetchDistributorConnectionsForDealer(dealerBusinessId);
    return rows.map(DistributorDealerConnection.fromJson).toList();
  }

  Future<PaginatedResult<NetworkMemberItem>> getDealersForDistributor({
    required String distributorBusinessId,
    String? searchQuery,
    int page = 0,
    int pageSize = PaginatedResult.defaultPageSize,
  }) async {
    final rows = await _service.fetchDistributorDealers(
      distributorBusinessId: distributorBusinessId,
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
        birthDate: row['birth_date'] != null
            ? DateTime.tryParse(row['birth_date'] as String)
            : null,
        anniversaryDate: row['anniversary_date'] != null
            ? DateTime.tryParse(row['anniversary_date'] as String)
            : null,
        photoUrl: row['photo_url'] as String?,
        userType: UserType.dealer,
        userStatus:
            UserStatus.fromDb(row['user_status'] as String? ?? 'ACTIVE'),
      );

      final dealerBusinessId = row['dealer_business_id'] as String;
      final business = Business(
        id: dealerBusinessId,
        businessName: row['business_name'] as String? ?? '',
        businessType: BusinessType.dealer,
        status: BusinessStatus.active,
        uniqueCode: row['business_unique_code'] as String? ?? '',
        shortCode: row['business_short_code'] as String?,
        gstNumber: row['business_gst_number'] as String?,
        address: row['business_address'] as String?,
        pincode: row['business_pincode'] as String?,
        latitude: (row['business_latitude'] as num?)?.toDouble(),
        longitude: (row['business_longitude'] as num?)?.toDouble(),
        visitingCardFrontPath: row['visiting_card_front_path'] as String?,
        visitingCardBackPath: row['visiting_card_back_path'] as String?,
      );

      final conn = DistributorDealerConnection(
        id: row['connection_id'] as String,
        distributorBusinessId: distributorBusinessId,
        dealerBusinessId: dealerBusinessId,
        status: AccessStatus.fromDb(
          row['connection_status'] as String? ?? 'PENDING',
        ),
        dealerBusiness: business,
        dealerOwnerProfile: profile,
        createdAt: row['connected_at'] != null
            ? DateTime.tryParse(row['connected_at'] as String)
            : null,
      );

      return NetworkMemberItem(
        profile: profile,
        business: business,
        dealerConnection: conn,
      );
    }).toList();

    return PaginatedResult.fromFetchedRows(
      items,
      page: page,
      pageSize: pageSize,
    );
  }

  Future<void> updateBusinessKycPolicy({
    required String businessId,
    required KycPolicy policy,
  }) =>
      _service.updateBusinessKycPolicy(
        businessId: businessId,
        policy: policy,
      );

  Future<ManufacturerOrderOffer> upsertManufacturerOrderOffer({
    required String businessId,
    required bool isEnabled,
    required double minBillAmount,
    required List<OrderOfferSlab> slabs,
  }) async {
    final json = await _service.upsertManufacturerOrderOffer(
      businessId: businessId,
      isEnabled: isEnabled,
      minBillAmount: minBillAmount,
      slabs: slabs.map((s) => s.toJson()).toList(),
    );
    return ManufacturerOrderOffer.fromJson(json);
  }

  Future<ManufacturerOrderOffer?> getManufacturerOrderOffer(
    String manufacturerBusinessId,
  ) async {
    final rows = await _service.fetchManufacturerOrderOffers(
      manufacturerIds: [manufacturerBusinessId],
    );
    if (rows.isEmpty) return null;
    return ManufacturerOrderOffer.fromJson(rows.first);
  }

  Future<List<ManufacturerOrderOffer>> getVisibleManufacturerOrderOffers({
    List<String>? manufacturerIds,
  }) async {
    final rows = await _service.fetchManufacturerOrderOffers(
      manufacturerIds: manufacturerIds,
    );
    return rows.map(ManufacturerOrderOffer.fromJson).toList();
  }

  Future<PaginatedResult<NetworkMemberItem>> getNetworkMembersForManufacturer({
    required String manufacturerBusinessId,
    required bool includeDistributors,
    required bool includeCarpenters,
    bool includeDealers = true,
    String? searchQuery,
    int page = 0,
    int pageSize = PaginatedResult.defaultPageSize,
  }) async {
    final rows = await _service.fetchManufacturerNetworkMembers(
      manufacturerBusinessId: manufacturerBusinessId,
      includeDistributors: includeDistributors,
      includeDealers: includeDealers,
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
        birthDate: row['birth_date'] != null
            ? DateTime.tryParse(row['birth_date'] as String)
            : null,
        anniversaryDate: row['anniversary_date'] != null
            ? DateTime.tryParse(row['anniversary_date'] as String)
            : null,
        photoUrl: row['photo_url'] as String?,
        userType: UserType.fromDb(row['user_type'] as String? ?? 'CARPENTER'),
        userStatus:
            UserStatus.fromDb(row['user_status'] as String? ?? 'ACTIVE'),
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
              shortCode: row['business_short_code'] as String?,
              gstNumber: row['business_gst_number'] as String?,
              address: row['business_address'] as String?,
              pincode: row['business_pincode'] as String?,
              latitude: (row['business_latitude'] as num?)?.toDouble(),
              longitude: (row['business_longitude'] as num?)?.toDouble(),
              visitingCardFrontPath: row['visiting_card_front_path'] as String?,
              visitingCardBackPath: row['visiting_card_back_path'] as String?,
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
        parentDistributorName: row['parent_distributor_name'] as String?,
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
    DateTime? birthDate,
    DateTime? anniversaryDate,
    bool updateDates = false,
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
        birthDate: birthDate,
        anniversaryDate: anniversaryDate,
        updateDates: updateDates,
        nickName: nickName,
        photoUrl: photoUrl,
        updatePhoto: updatePhoto,
      );

  Future<List<ManufacturerDistributorConnection>>
      getManufacturerConnectionsForDistributor(
    String distributorBusinessId,
  ) async {
    final rows = await _service.fetchManufacturerConnectionsForDistributor(
      distributorBusinessId,
    );
    return rows.map(ManufacturerDistributorConnection.fromJson).toList();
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

  Future<List<UserProfile>> searchInvitedCarpentersForDealer({
    required String dealerBusinessId,
    String? searchQuery,
    int limit = 20,
  }) async {
    final rows = await _service.searchInvitedCarpentersForDealer(
      dealerBusinessId: dealerBusinessId,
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

  Future<PaginatedResult<OrderingCarpenterSummary>>
      getOrderingCarpentersForDealer(
    String dealerBusinessId, {
    int page = 0,
    int pageSize = PaginatedResult.defaultPageSize,
  }) async {
    final rows = await _service.fetchOrderingCarpentersForDealer(
      dealerBusinessId,
      page: page,
      pageSize: pageSize,
    );
    return PaginatedResult.fromFetchedRows(
      rows.map(OrderingCarpenterSummary.fromJson).toList(),
      page: page,
      pageSize: pageSize,
    );
  }

  Future<List<CarpenterOrderPartner>> getCarpenterOrderPartners() async {
    final rows = await _service.fetchCarpenterOrderPartners();
    return rows.map(CarpenterOrderPartner.fromJson).toList();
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
}
