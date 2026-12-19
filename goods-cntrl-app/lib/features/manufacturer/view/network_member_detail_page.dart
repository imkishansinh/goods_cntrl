import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/di/injection.dart';
import '../../../core/errors/failures.dart';
import '../../../core/utils/external_launcher.dart';
import '../../../core/utils/text_input_rules.dart';
import '../../../core/widgets/order_item_qty_label.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../data/repositories/auth_repository.dart';
import '../../../data/repositories/business_repository.dart';
import '../../../data/repositories/kyc_repository.dart';
import '../../../data/repositories/order_repository.dart';
import '../../../data/repositories/reward_repository.dart';
import '../../../domain/enums/app_enums.dart';
import '../../../domain/models/business.dart';
import '../../../domain/models/kyc.dart';
import '../../../domain/models/order.dart';
import '../../../domain/models/reward.dart';
import '../../auth/bloc/auth_bloc.dart';
import '../launcher/network_member_detail_launcher.dart';
import '../navigation/manufacturer_navigator.dart';

class NetworkMemberDetailPage extends StatefulWidget {
  const NetworkMemberDetailPage({super.key, required this.args});

  final NetworkMemberDetailArgs args;

  @override
  State<NetworkMemberDetailPage> createState() =>
      _NetworkMemberDetailPageState();
}

class _NetworkMemberDetailPageState extends State<NetworkMemberDetailPage> {
  final _businessRepo = getIt<BusinessRepository>();
  final _authRepo = getIt<AuthRepository>();
  final _kycRepo = getIt<KycRepository>();
  final _orderRepo = getIt<OrderRepository>();
  final _rewardRepo = getIt<RewardRepository>();
  final _navigator = getIt<ManufacturerNavigator>();

  late NetworkMemberItem _member;
  bool _changed = false;
  bool _updatingStatus = false;

  // Business visiting cards
  String? _visitingFrontUrl;
  String? _visitingBackUrl;

  // KYC state
  UserKycModel? _kyc;
  bool _loadingKyc = true;
  bool _reviewingKyc = false;
  bool _showFullAadhaar = false;
  bool _showKycDocuments = false;
  bool _loadingKycDocuments = false;
  String? _frontSignedUrl;
  String? _backSignedUrl;
  String? _pdfSignedUrl;

  // Carpenter 360°: Rewards summary, Orders (last 4 preview), Claims & Redemptions (last 4 preview)
  static const int _previewLimit = 4;

  CarpenterManufacturerRewardSummary? _rewardSummary;
  bool _loadingRewardSummary = false;

  List<OrderModel> _carpenterOrders = const [];
  bool _ordersHasMore = false;
  bool _loadingOrders = false;

  bool _showRedemptions = false;
  List<RewardClaim> _carpenterClaims = const [];
  List<RewardRedemption> _carpenterRedemptions = const [];
  bool _rewardsHasMore = false;
  bool _loadingRewardRequests = false;

  @override
  void initState() {
    super.initState();
    _member = widget.args.member;
    _loadKyc();
    _loadBusinessCardUrls();
    if (_member.isCarpenter) {
      _loadCarpenter360Data();
    }
  }

  Future<void> _loadBusinessCardUrls() async {
    final biz = _member.business;
    if (biz == null) return;
    try {
      String? front;
      String? back;
      if (biz.visitingCardFrontPath != null &&
          biz.visitingCardFrontPath!.isNotEmpty) {
        front = await _authRepo.createVisitingCardSignedUrl(
          biz.visitingCardFrontPath!,
        );
      }
      if (biz.visitingCardBackPath != null &&
          biz.visitingCardBackPath!.isNotEmpty) {
        back = await _authRepo.createVisitingCardSignedUrl(
          biz.visitingCardBackPath!,
        );
      }
      if (mounted) {
        setState(() {
          _visitingFrontUrl = front;
          _visitingBackUrl = back;
        });
      }
    } catch (_) {}
  }

  Future<void> _loadCarpenter360Data() async {
    await Future.wait([
      _loadCarpenterRewardSummary(),
      _loadCarpenterOrders(),
      _loadCarpenterRewardRequests(),
    ]);
  }

  Future<void> _loadCarpenterRewardSummary() async {
    final mfg = context.read<AuthBloc>().state.primaryBusiness;
    if (mfg == null || !_member.isCarpenter) return;
    setState(() => _loadingRewardSummary = true);
    try {
      final summary = await _rewardRepo.getManufacturerCarpenterRewardSummary(
        businessId: mfg.id,
        carpenterUserId: _member.profile.id,
      );
      if (mounted) setState(() => _rewardSummary = summary);
    } catch (_) {
      // Ignore if reward program not active
    } finally {
      if (mounted) setState(() => _loadingRewardSummary = false);
    }
  }

  Future<void> _loadCarpenterOrders() async {
    final mfg = context.read<AuthBloc>().state.primaryBusiness;
    if (mfg == null || !_member.isCarpenter) return;

    setState(() => _loadingOrders = true);
    try {
      final res = await _orderRepo.getOrdersForManufacturer(
        mfg.id,
        orderType: OrderType.carpenter,
        carpenterUserId: _member.profile.id,
        page: 0,
        pageSize: _previewLimit,
      );
      if (mounted) {
        setState(() {
          _carpenterOrders = res.items;
          _ordersHasMore = res.hasMore;
        });
      }
    } catch (_) {
      // Keep existing state
    } finally {
      if (mounted) setState(() => _loadingOrders = false);
    }
  }

  Future<void> _loadCarpenterRewardRequests() async {
    final mfg = context.read<AuthBloc>().state.primaryBusiness;
    if (mfg == null || !_member.isCarpenter) return;

    setState(() => _loadingRewardRequests = true);
    try {
      if (_showRedemptions) {
        final res = await _rewardRepo.getManufacturerRedemptionsPage(
          businessId: mfg.id,
          carpenterUserId: _member.profile.id,
          page: 0,
          pageSize: _previewLimit,
        );
        if (mounted) {
          setState(() {
            _carpenterRedemptions = res.items;
            _rewardsHasMore = res.hasMore;
          });
        }
      } else {
        final res = await _rewardRepo.getManufacturerClaimsPage(
          businessId: mfg.id,
          carpenterUserId: _member.profile.id,
          page: 0,
          pageSize: _previewLimit,
        );
        if (mounted) {
          setState(() {
            _carpenterClaims = res.items;
            _rewardsHasMore = res.hasMore;
          });
        }
      }
    } catch (_) {
      // Ignore if reward program unavailable
    } finally {
      if (mounted) setState(() => _loadingRewardRequests = false);
    }
  }

  Future<void> _openAllCarpenterOrders() async {
    final mfg = context.read<AuthBloc>().state.primaryBusiness;
    if (mfg == null) return;
    await _navigator.openCarpenterOrdersHistory(
      context,
      manufacturerBusinessId: mfg.id,
      carpenterUserId: _member.profile.id,
      carpenterName: _member.profile.fullName,
    );
  }

  Future<void> _openAllCarpenterRewards() async {
    final mfg = context.read<AuthBloc>().state.primaryBusiness;
    if (mfg == null) return;
    final res = await _navigator.openCarpenterRewardsHistory(
      context,
      manufacturerBusinessId: mfg.id,
      carpenterUserId: _member.profile.id,
      carpenterName: _member.profile.fullName,
      initialShowRedemptions: _showRedemptions,
    );
    if (res?.changed == true && mounted) {
      await _loadCarpenter360Data();
    }
  }

  Future<void> _loadKyc() async {
    setState(() => _loadingKyc = true);
    try {
      final kyc = await _kycRepo.getUserKyc(_member.profile.id);
      if (mounted) {
        setState(() {
          _kyc = kyc;
          _showKycDocuments = false;
          _frontSignedUrl = null;
          _backSignedUrl = null;
          _pdfSignedUrl = null;
        });
      }
    } catch (_) {
      // Keep null KYC if fetch fails
    } finally {
      if (mounted) setState(() => _loadingKyc = false);
    }
  }

  Future<void> _toggleKycDocuments() async {
    final kyc = _kyc;
    if (kyc == null) return;

    if (_showKycDocuments) {
      setState(() => _showKycDocuments = false);
      return;
    }

    // For PDF documents, lazily sign and open directly.
    if (kyc.documentType != KycDocumentType.aadhaarImage) {
      if (_pdfSignedUrl != null) {
        await launchExternalUrl(context, _pdfSignedUrl!);
        return;
      }
      if (kyc.pdfStoragePath == null) return;
      setState(() => _loadingKycDocuments = true);
      try {
        final pdfUrl = await _kycRepo.createSignedDocumentUrl(
          kyc.pdfStoragePath!,
        );
        if (mounted) {
          setState(() => _pdfSignedUrl = pdfUrl);
          await launchExternalUrl(context, pdfUrl);
        }
      } on AppFailure catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(e.message)),
          );
        }
      } finally {
        if (mounted) setState(() => _loadingKycDocuments = false);
      }
      return;
    }

    // For Aadhaar images, sign URLs only once on first expand.
    if (_frontSignedUrl != null || _backSignedUrl != null) {
      setState(() => _showKycDocuments = true);
      return;
    }

    setState(() => _loadingKycDocuments = true);
    try {
      String? frontUrl;
      String? backUrl;
      if (kyc.frontStoragePath != null) {
        frontUrl = await _kycRepo.createSignedDocumentUrl(
          kyc.frontStoragePath!,
        );
      }
      if (kyc.backStoragePath != null) {
        backUrl = await _kycRepo.createSignedDocumentUrl(
          kyc.backStoragePath!,
        );
      }
      if (mounted) {
        setState(() {
          _frontSignedUrl = frontUrl;
          _backSignedUrl = backUrl;
          _showKycDocuments = true;
        });
      }
    } on AppFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } finally {
      if (mounted) setState(() => _loadingKycDocuments = false);
    }
  }

  Future<void> _reviewKyc(KycStatus decision) async {
    String? reason;
    if (decision == KycStatus.rejected) {
      final ctrl = TextEditingController();
      reason = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Reject KYC'),
          content: TextField(
            controller: ctrl,
            maxLines: 3,
            inputFormatters: [TextInputRules.addressOrNotesFormatter],
            decoration: const InputDecoration(
              labelText: 'Rejection Reason',
              hintText: 'e.g. Blurry Aadhaar photo, please re-upload',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
              child: const Text('Reject'),
            ),
          ],
        ),
      );
      ctrl.dispose();
      if (reason == null || !mounted) return;
    }

    setState(() => _reviewingKyc = true);
    try {
      await _kycRepo.reviewUserKyc(
        userId: _member.profile.id,
        status: decision,
        rejectionReason: reason,
      );
      _changed = true;
      await _loadKyc();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              decision == KycStatus.verified
                  ? 'KYC marked as Verified'
                  : 'KYC rejected — user notified to re-upload',
            ),
          ),
        );
      }
    } on AppFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } finally {
      if (mounted) setState(() => _reviewingKyc = false);
    }
  }

  Future<void> _editUser() async {
    final res = await _navigator.openUserEditor(
      context,
      profile: _member.profile,
    );
    if (res?.updated == true && mounted) {
      _changed = true;
      try {
        final refreshed = await _authRepo.getProfile(_member.profile.id);
        if (refreshed != null && mounted) {
          setState(() {
            _member = NetworkMemberItem(
              profile: refreshed,
              business: _member.business,
              connection: _member.connection,
              dealerConnection: _member.dealerConnection,
              parentDistributorName: _member.parentDistributorName,
            );
          });
        }
      } catch (_) {}
    }
  }

  Future<void> _updateConnectionStatus(AccessStatus newStatus) async {
    final conn = _member.connection;
    final myUserId = context.read<AuthBloc>().state.profile?.id;
    if (conn == null || myUserId == null) return;

    setState(() => _updatingStatus = true);
    try {
      await _businessRepo.updateDistributorConnectionStatus(
        connectionId: conn.id,
        status: newStatus,
        approvedByUserId: myUserId,
      );
      if (mounted) {
        setState(() {
          _changed = true;
          _member = NetworkMemberItem(
            profile: _member.profile,
            business: _member.business,
            connection: ManufacturerDistributorConnection(
              id: conn.id,
              manufacturerBusinessId: conn.manufacturerBusinessId,
              distributorBusinessId: conn.distributorBusinessId,
              status: newStatus,
              distributorBusiness: conn.distributorBusiness,
              manufacturerBusiness: conn.manufacturerBusiness,
              createdAt: conn.createdAt,
            ),
            dealerConnection: _member.dealerConnection,
            parentDistributorName: _member.parentDistributorName,
          );
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Distributor status updated to ${newStatus.label}'),
          ),
        );
      }
    } on AppFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } finally {
      if (mounted) setState(() => _updatingStatus = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final user = _member.profile;
    final business = _member.business;
    final conn = _member.connection;
    final dateFmt = DateFormat('dd MMM yyyy');
    final isRewardAllowed =
        context.watch<AuthBloc>().state.isRewardProgramAllowed;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        context.pop(NetworkMemberDetailResult(changed: _changed));
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text('${user.userType.label} Details'),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () =>
                context.pop(NetworkMemberDetailResult(changed: _changed)),
          ),
          actions: [
            IconButton(
              tooltip: 'Edit Personal Details',
              icon: const Icon(Icons.edit_outlined),
              onPressed: _editUser,
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    UserAvatar(
                      name: user.fullName,
                      photoUrl: user.photoUrl,
                      radius: 32,
                      backgroundColor: _member.isDistributor
                          ? theme.colorScheme.primaryContainer
                          : theme.colorScheme.secondaryContainer,
                      foregroundColor: _member.isDistributor
                          ? theme.colorScheme.onPrimaryContainer
                          : theme.colorScheme.onSecondaryContainer,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            user.fullName,
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          if (user.nickName != null &&
                              user.nickName!.trim().isNotEmpty)
                            Text(
                              'Also known as ${user.nickName}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              StatusBadge(
                                label: user.userType.label,
                                color: _member.isDistributor
                                    ? Colors.teal
                                    : _member.isDealer
                                        ? Colors.deepOrange.shade700
                                        : Colors.indigo,
                              ),
                              if (conn != null) StatusBadge.access(conn.status),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Personal & Contact Details',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(
                          Icons.phone_outlined,
                          size: 18,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                user.mobile.isNotEmpty ? user.mobile : '-',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if (user.email != null && user.email!.isNotEmpty)
                                Text(
                                  user.email!,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (user.mobile.isNotEmpty)
                          IconButton.filledTonal(
                            visualDensity: VisualDensity.compact,
                            tooltip: 'Call ${user.fullName}',
                            icon: const Icon(Icons.call, size: 18),
                            onPressed: () =>
                                launchPhoneCall(context, user.mobile),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 14,
                      runSpacing: 6,
                      children: [
                        _CompactInfoItem(
                          icon: Icons.person_outline,
                          text: user.gender.label,
                        ),
                        _CompactInfoItem(
                          icon: Icons.cake_outlined,
                          text: user.birthDate != null
                              ? dateFmt.format(user.birthDate!)
                              : 'DOB not set',
                        ),
                        if (user.anniversaryDate != null)
                          _CompactInfoItem(
                            icon: Icons.celebration_outlined,
                            text: dateFmt.format(user.anniversaryDate!),
                          ),
                      ],
                    ),
                    if (user.formattedAddress != null &&
                        user.formattedAddress!.trim().isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.location_on_outlined,
                            size: 16,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              user.formattedAddress!,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (business != null) ...[
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                        child: Text(
                          'Business Details',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ),
                      ListTile(
                        leading: const Icon(Icons.storefront_outlined),
                        title: const Text('Business Name'),
                        subtitle: Text(business.displayNameWithShortCode),
                      ),
                      if (_member.parentDistributorName != null &&
                          _member.parentDistributorName!.isNotEmpty)
                        ListTile(
                          leading: const Icon(Icons.hub_outlined),
                          title: const Text('Connected Distributor'),
                          subtitle: Text(_member.parentDistributorName!),
                        ),
                      if (business.shortCode != null &&
                          business.shortCode!.trim().isNotEmpty)
                        ListTile(
                          leading: const Icon(Icons.badge_outlined),
                          title: const Text('Business Short Code'),
                          subtitle: Text(business.shortCode!),
                        ),
                      if (business.gstNumber != null &&
                          business.gstNumber!.trim().isNotEmpty)
                        ListTile(
                          leading: const Icon(Icons.receipt_long_outlined),
                          title: const Text('GST Number'),
                          subtitle: Text(business.gstNumber!),
                        ),
                      ListTile(
                        leading: const Icon(Icons.qr_code_2),
                        title: const Text('Invite Code'),
                        subtitle: Text(business.uniqueCode),
                      ),
                      ListTile(
                        leading: const Icon(Icons.pin_drop_outlined),
                        title: const Text('Business Address'),
                        subtitle:
                            Text(business.formattedAddress ?? 'Not provided'),
                      ),
                      if (business.hasGpsLocation)
                        ListTile(
                          leading: const Icon(Icons.my_location_outlined),
                          title: const Text('GPS Location'),
                          subtitle: Text(
                            '${business.latitude!.toStringAsFixed(5)}, ${business.longitude!.toStringAsFixed(5)}',
                          ),
                          trailing: OutlinedButton.icon(
                            onPressed: () => launchExternalUrl(
                              context,
                              business.googleMapsUrl!,
                            ),
                            icon: const Icon(Icons.map_outlined, size: 16),
                            label: const Text('Maps'),
                          ),
                        ),
                      if (_visitingFrontUrl != null ||
                          _visitingBackUrl != null) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Marketing / Visiting ID Card',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  if (_visitingFrontUrl != null)
                                    Expanded(
                                      child: _ImagePreviewTile(
                                        label: 'Front',
                                        url: _visitingFrontUrl!,
                                      ),
                                    ),
                                  if (_visitingFrontUrl != null &&
                                      _visitingBackUrl != null)
                                    const SizedBox(width: 10),
                                  if (_visitingBackUrl != null)
                                    Expanded(
                                      child: _ImagePreviewTile(
                                        label: 'Back',
                                        url: _visitingBackUrl!,
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (conn != null && _member.isDistributor) ...[
                        const Divider(height: 1),
                        Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              if (conn.status != AccessStatus.blocked)
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: _updatingStatus
                                        ? null
                                        : () => _updateConnectionStatus(
                                              AccessStatus.blocked,
                                            ),
                                    icon: Icon(
                                      conn.status == AccessStatus.pending
                                          ? Icons.close_rounded
                                          : Icons.block,
                                    ),
                                    label: Text(
                                      conn.status == AccessStatus.pending
                                          ? 'Reject'
                                          : 'Block',
                                    ),
                                  ),
                                ),
                              if (conn.status != AccessStatus.blocked &&
                                  conn.status != AccessStatus.active)
                                const SizedBox(width: 10),
                              if (conn.status != AccessStatus.active)
                                Expanded(
                                  child: FilledButton.icon(
                                    onPressed: _updatingStatus
                                        ? null
                                        : () => _updateConnectionStatus(
                                              AccessStatus.active,
                                            ),
                                    icon: Icon(
                                      conn.status == AccessStatus.blocked
                                          ? Icons.lock_open_outlined
                                          : Icons.check_circle_outline,
                                    ),
                                    label: Text(
                                      switch (conn.status) {
                                        AccessStatus.pending => 'Approve',
                                        AccessStatus.blocked => 'Unblock',
                                        AccessStatus.inactive => 'Activate',
                                        AccessStatus.active => 'Active',
                                      },
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            _buildKycCard(theme),

            // Carpenter 360° Sections: Rewards Summary, Orders, Reward Claims & Redemptions
            if (_member.isCarpenter) ...[
              if (isRewardAllowed ||
                  (_rewardSummary != null && _rewardSummary!.hasAnyActivity)) ...[
                const SizedBox(height: 12),
                _buildCarpenterRewardSummaryCard(theme),
              ],
              const SizedBox(height: 12),
              _buildCarpenterOrdersCard(theme),
              if (isRewardAllowed ||
                  (_rewardSummary != null && _rewardSummary!.hasAnyActivity)) ...[
                const SizedBox(height: 12),
                _buildCarpenterRewardsHistoryCard(theme),
              ],
            ],

            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _editUser,
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Edit Personal Details'),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Widget _buildCarpenterRewardSummaryCard(ThemeData theme) {
    final s = _rewardSummary;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.stars_outlined,
                  size: 20,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  'Reward Points Summary',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: theme.colorScheme.primary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_loadingRewardSummary)
              const Center(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: CircularProgressIndicator(),
                ),
              )
            else
              Row(
                children: [
                  Expanded(
                    child: _StatMetricTile(
                      label: 'Earned So Far',
                      value: '${s?.lifetimeEarnedPoints ?? 0} pts',
                      highlight: true,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _StatMetricTile(
                      label: 'Available',
                      value: '${s?.availablePoints ?? 0} pts',
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _StatMetricTile(
                      label: 'Redeemed',
                      value: '${s?.lifetimeRedeemedPoints ?? 0} pts',
                    ),
                  ),
                ],
              ),
            if (s != null &&
                (s.paidRedemptionsRupees > 0 ||
                    s.pendingRedemptionsRupees > 0)) ...[
              const SizedBox(height: 10),
              Text(
                'Payouts — Paid: ₹${s.paidRedemptionsRupees.toStringAsFixed(0)} • '
                'Pending: ₹${s.pendingRedemptionsRupees.toStringAsFixed(0)}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCarpenterOrdersCard(ThemeData theme) {
    final dateFmt = DateFormat('dd MMM yyyy, hh:mm a');
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.receipt_long_outlined,
                  size: 20,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Recent Orders',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),
                if (_carpenterOrders.isNotEmpty)
                  TextButton(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: _openAllCarpenterOrders,
                    child: const Text('View All'),
                  ),
                IconButton(
                  tooltip: 'Refresh Orders',
                  icon: const Icon(Icons.refresh, size: 18),
                  onPressed: _loadCarpenterOrders,
                ),
              ],
            ),
            if (_loadingOrders)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_carpenterOrders.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  'No orders placed by or for this Carpenter yet.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              )
            else ...[
              const SizedBox(height: 6),
              for (var i = 0; i < _carpenterOrders.length; i++) ...[
                if (i > 0) const Divider(height: 16),
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => _navigator.openOrderDetail(
                    context,
                    order: _carpenterOrders[i],
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                _carpenterOrders[i].orderNumber,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            StatusBadge.order(_carpenterOrders[i].status),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          [
                            if (_carpenterOrders[i].dealerName != null)
                              'Dealer: ${_carpenterOrders[i].dealerName}',
                            'Distributor: ${_carpenterOrders[i].distributorName ?? '-'}',
                          ].join(' • '),
                          style: theme.textTheme.bodySmall,
                        ),
                        const SizedBox(height: 4),
                        for (final item in _carpenterOrders[i].items)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 2),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    item.formattedProductDisplayName,
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ),
                                OrderItemQtyLabel(item: item),
                              ],
                            ),
                          ),
                        if (_carpenterOrders[i].guest != null)
                          Text(
                            'Customer: ${_carpenterOrders[i].guest!.name}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        Text(
                          dateFmt.format(
                            _carpenterOrders[i].createdAt.toLocal(),
                          ),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              if (_ordersHasMore) ...[
                const SizedBox(height: 8),
                Center(
                  child: OutlinedButton.icon(
                    onPressed: _openAllCarpenterOrders,
                    icon: const Icon(Icons.open_in_new, size: 16),
                    label: const Text('Load More Orders'),
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCarpenterRewardsHistoryCard(ThemeData theme) {
    final dateFmt = DateFormat('dd MMM yyyy, hh:mm a');
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.qr_code_scanner,
                  size: 20,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Reward Claims & Redemptions',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),
                if ((_showRedemptions && _carpenterRedemptions.isNotEmpty) ||
                    (!_showRedemptions && _carpenterClaims.isNotEmpty))
                  TextButton(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: _openAllCarpenterRewards,
                    child: const Text('View All'),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                ChoiceChip(
                  label: const Text('QR Scans'),
                  selected: !_showRedemptions,
                  onSelected: (_) {
                    setState(() => _showRedemptions = false);
                    _loadCarpenterRewardRequests();
                  },
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Redemptions'),
                  selected: _showRedemptions,
                  onSelected: (_) {
                    setState(() => _showRedemptions = true);
                    _loadCarpenterRewardRequests();
                  },
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (_loadingRewardRequests)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (!_showRedemptions && _carpenterClaims.isEmpty)
              Text(
                'No QR scans claimed by this Carpenter yet.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              )
            else if (_showRedemptions && _carpenterRedemptions.isEmpty)
              Text(
                'No redemption requests from this Carpenter yet.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              )
            else if (!_showRedemptions) ...[
              for (var i = 0; i < _carpenterClaims.length; i++) ...[
                if (i > 0) const Divider(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _carpenterClaims[i].formattedProductDisplayName,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          Text(
                            '+${_carpenterClaims[i].points} pts'
                            '${_carpenterClaims[i].lotCode != null ? ' • ${_carpenterClaims[i].lotCode}' : ''}'
                            '${_carpenterClaims[i].createdAt != null ? ' • ${dateFmt.format(_carpenterClaims[i].createdAt!.toLocal())}' : ''}',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    StatusBadge(
                      label: _carpenterClaims[i].status.label,
                      color: switch (_carpenterClaims[i].status) {
                        RewardClaimStatus.approved => Colors.green,
                        RewardClaimStatus.pending => Colors.orange,
                        RewardClaimStatus.rejected => Colors.red,
                      },
                    ),
                  ],
                ),
              ],
            ] else ...[
              for (var i = 0; i < _carpenterRedemptions.length; i++) ...[
                if (i > 0) const Divider(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${_carpenterRedemptions[i].points} pts • ₹${_carpenterRedemptions[i].rupeesAmount.toStringAsFixed(2)}',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          if (_carpenterRedemptions[i].createdAt != null)
                            Text(
                              dateFmt.format(
                                _carpenterRedemptions[i].createdAt!.toLocal(),
                              ),
                              style: theme.textTheme.bodySmall,
                            ),
                        ],
                      ),
                    ),
                    if (_carpenterRedemptions[i].status ==
                            RewardRedemptionStatus.pending ||
                        _carpenterRedemptions[i].status ==
                            RewardRedemptionStatus.approved)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: TextButton(
                          onPressed: () async {
                            await _rewardRepo.reviewRedemption(
                              redemptionId: _carpenterRedemptions[i].id,
                              status: RewardRedemptionStatus.paid,
                            );
                            await _loadCarpenter360Data();
                          },
                          child: const Text('Mark Paid'),
                        ),
                      ),
                    StatusBadge(
                      label: _carpenterRedemptions[i].status.label,
                      color: switch (_carpenterRedemptions[i].status) {
                        RewardRedemptionStatus.paid => Colors.green,
                        RewardRedemptionStatus.approved => Colors.blue,
                        RewardRedemptionStatus.pending => Colors.orange,
                        RewardRedemptionStatus.rejected => Colors.red,
                      },
                    ),
                  ],
                ),
              ],
            ],
            if (_rewardsHasMore) ...[
              const SizedBox(height: 8),
              Center(
                child: OutlinedButton.icon(
                  onPressed: _openAllCarpenterRewards,
                  icon: const Icon(Icons.open_in_new, size: 16),
                  label: const Text('Load More'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildKycCard(ThemeData theme) {
    final colorScheme = theme.colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.verified_user_outlined, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Aadhaar KYC',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: colorScheme.primary,
                    ),
                  ),
                ),
                StatusBadge.kyc(_kyc?.status),
              ],
            ),
            const SizedBox(height: 10),
            if (_loadingKyc)
              const Center(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: CircularProgressIndicator(),
                ),
              )
            else if (_kyc == null)
              Text(
                'This member has not submitted Aadhaar KYC yet.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              )
            else ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Aadhaar: ${_showFullAadhaar ? _kyc!.formattedAadhaar : _kyc!.maskedAadhaar}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  IconButton(
                    tooltip:
                        _showFullAadhaar ? 'Mask number' : 'Show full number',
                    icon: Icon(
                      _showFullAadhaar
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      size: 20,
                    ),
                    onPressed: () =>
                        setState(() => _showFullAadhaar = !_showFullAadhaar),
                  ),
                ],
              ),
              Text(
                'Type: ${_kyc!.documentType.label}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              if (_kyc!.documentType == KycDocumentType.aadhaarImage) ...[
                if (_kyc!.frontStoragePath != null ||
                    _kyc!.backStoragePath != null) ...[
                  OutlinedButton.icon(
                    onPressed: _loadingKycDocuments ? null : _toggleKycDocuments,
                    icon: _loadingKycDocuments
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(
                            _showKycDocuments
                                ? Icons.visibility_off_outlined
                                : Icons.badge_outlined,
                            size: 18,
                          ),
                    label: Text(
                      _loadingKycDocuments
                          ? 'Loading Aadhaar Images...'
                          : _showKycDocuments
                              ? 'Hide Aadhaar Images'
                              : 'View Aadhaar Images',
                    ),
                  ),
                  if (_showKycDocuments &&
                      (_frontSignedUrl != null || _backSignedUrl != null)) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        if (_frontSignedUrl != null)
                          Expanded(
                            child: _ImagePreviewTile(
                              label: 'Front',
                              url: _frontSignedUrl!,
                            ),
                          ),
                        if (_frontSignedUrl != null && _backSignedUrl != null)
                          const SizedBox(width: 10),
                        if (_backSignedUrl != null)
                          Expanded(
                            child: _ImagePreviewTile(
                              label: 'Back',
                              url: _backSignedUrl!,
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ] else if (_kyc!.pdfStoragePath != null) ...[
                OutlinedButton.icon(
                  onPressed: _loadingKycDocuments ? null : _toggleKycDocuments,
                  icon: _loadingKycDocuments
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.picture_as_pdf_outlined),
                  label: Text(
                    _loadingKycDocuments
                        ? 'Opening Aadhaar PDF...'
                        : 'Open Aadhaar PDF',
                  ),
                ),
              ],
              if (_kyc!.status == KycStatus.rejected &&
                  _kyc!.rejectionReason != null) ...[
                const SizedBox(height: 8),
                Text(
                  'Rejection Reason: ${_kyc!.rejectionReason}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.error,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  if (_kyc!.status != KycStatus.rejected)
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _reviewingKyc
                            ? null
                            : () => _reviewKyc(KycStatus.rejected),
                        icon: const Icon(Icons.cancel_outlined),
                        label: const Text('Reject'),
                      ),
                    ),
                  if (_kyc!.status != KycStatus.rejected &&
                      _kyc!.status != KycStatus.verified)
                    const SizedBox(width: 10),
                  if (_kyc!.status != KycStatus.verified)
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _reviewingKyc
                            ? null
                            : () => _reviewKyc(KycStatus.verified),
                        icon: const Icon(Icons.verified_outlined),
                        label: const Text('Verify KYC'),
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CompactInfoItem extends StatelessWidget {
  const _CompactInfoItem({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          icon,
          size: 15,
          color: theme.colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: 5),
        Text(
          text,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _StatMetricTile extends StatelessWidget {
  const _StatMetricTile({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: highlight
            ? theme.colorScheme.primaryContainer
            : theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: highlight
                  ? theme.colorScheme.onPrimaryContainer
                  : theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.bold,
              color: highlight ? theme.colorScheme.onPrimaryContainer : null,
            ),
          ),
        ],
      ),
    );
  }
}

class _ImagePreviewTile extends StatelessWidget {
  const _ImagePreviewTile({required this.label, required this.url});

  final String label;
  final String url;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall,
        ),
        const SizedBox(height: 4),
        InkWell(
          onTap: () => launchExternalUrl(context, url),
          borderRadius: BorderRadius.circular(8),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: AspectRatio(
              aspectRatio: 16 / 10,
              child: Image.network(
                url,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Container(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  alignment: Alignment.center,
                  child: const Icon(Icons.broken_image_outlined),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
