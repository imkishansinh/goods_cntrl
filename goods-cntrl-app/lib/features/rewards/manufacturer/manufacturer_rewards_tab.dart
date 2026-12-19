import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/di/injection.dart';
import '../../../app/router/deep_link_normalizer.dart';
import '../../../core/errors/failures.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../../../core/widgets/paginated_list_view.dart';
import '../../../core/widgets/profile_avatar_button.dart';
import '../../../core/widgets/qr_scanner_page.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../data/repositories/business_repository.dart';
import '../../../data/repositories/product_repository.dart';
import '../../../data/repositories/reward_repository.dart';
import '../../../domain/models/business.dart';
import '../../../domain/models/product.dart';
import '../../../domain/models/reward.dart';
import '../../auth/bloc/auth_bloc.dart';
import '../../manufacturer/navigation/manufacturer_navigator.dart';
import 'reward_lot_detail_page.dart';

enum _MfgRewardSection { requests, lots, investigate }

class ManufacturerRewardsTab extends StatefulWidget {
  const ManufacturerRewardsTab({super.key});

  @override
  State<ManufacturerRewardsTab> createState() => _ManufacturerRewardsTabState();
}

class _ManufacturerRewardsTabState extends State<ManufacturerRewardsTab> {
  final _rewardRepo = getIt<RewardRepository>();
  final _productRepo = getIt<ProductRepository>();
  final _businessRepo = getIt<BusinessRepository>();
  final _navigator = getIt<ManufacturerNavigator>();

  _MfgRewardSection _section = _MfgRewardSection.requests;
  bool _showRedemptions = false;

  // Requests state
  List<RewardClaim> _claims = const [];
  List<RewardRedemption> _redemptions = const [];
  String? _selectedCarpenterId;
  String? _selectedCarpenterName;
  RewardClaimStatus? _claimStatusFilter;
  int _reqPage = 0;
  bool _reqHasMore = false;
  bool _reqLoading = true;
  bool _reqLoadingMore = false;
  String? _reqError;

  // Lots state
  List<RewardQrLot> _lots = const [];
  int _lotsPage = 0;
  bool _lotsHasMore = false;
  bool _lotsLoading = true;
  bool _lotsLoadingMore = false;
  String? _lotsError;

  // QR Investigation state
  final _qrLookupCtrl = TextEditingController();
  List<RewardQrInvestigationResult> _lookupResults = const [];
  bool _lookupLoading = false;
  bool _lookupSearched = false;
  String? _lookupError;

  List<Product> _products = const [];

  @override
  void initState() {
    super.initState();
    _loadInitial();
  }

  @override
  void dispose() {
    _qrLookupCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadInitial() async {
    final business = context.read<AuthBloc>().state.primaryBusiness;
    if (business == null) return;
    await Future.wait([
      _loadRequests(reset: true),
      _loadLots(reset: true),
      _loadProducts(business.id),
    ]);
  }

  Future<void> _loadProducts(String businessId) async {
    try {
      final products = await _productRepo.getProducts(
        manufacturerBusinessId: businessId,
      );
      if (mounted) {
        setState(() => _products = products);
      }
    } catch (_) {}
  }

  Future<void> _loadRequests({required bool reset}) async {
    final business = context.read<AuthBloc>().state.primaryBusiness;
    if (business == null) return;

    if (reset) {
      setState(() {
        _reqLoading = true;
        _reqError = null;
        _reqPage = 0;
      });
    } else {
      if (_reqLoadingMore || !_reqHasMore) return;
      setState(() => _reqLoadingMore = true);
    }

    try {
      final nextPage = reset ? 0 : _reqPage + 1;
      if (_showRedemptions) {
        final res = await _rewardRepo.getManufacturerRedemptionsPage(
          businessId: business.id,
          carpenterUserId: _selectedCarpenterId,
          page: nextPage,
        );
        if (mounted) {
          setState(() {
            _redemptions =
                reset ? res.items : [..._redemptions, ...res.items];
            _reqPage = nextPage;
            _reqHasMore = res.hasMore;
          });
        }
      } else {
        final res = await _rewardRepo.getManufacturerClaimsPage(
          businessId: business.id,
          carpenterUserId: _selectedCarpenterId,
          status: _claimStatusFilter,
          page: nextPage,
        );
        if (mounted) {
          setState(() {
            _claims = reset ? res.items : [..._claims, ...res.items];
            _reqPage = nextPage;
            _reqHasMore = res.hasMore;
          });
        }
      }
    } catch (e) {
      if (mounted && reset) setState(() => _reqError = e.toString());
    } finally {
      if (mounted) {
        setState(() {
          _reqLoading = false;
          _reqLoadingMore = false;
        });
      }
    }
  }

  Future<void> _loadLots({required bool reset}) async {
    final business = context.read<AuthBloc>().state.primaryBusiness;
    if (business == null) return;

    if (reset) {
      setState(() {
        _lotsLoading = true;
        _lotsError = null;
        _lotsPage = 0;
      });
    } else {
      if (_lotsLoadingMore || !_lotsHasMore) return;
      setState(() => _lotsLoadingMore = true);
    }

    try {
      final nextPage = reset ? 0 : _lotsPage + 1;
      final res = await _rewardRepo.getManufacturerLotsPage(
        businessId: business.id,
        page: nextPage,
      );
      if (mounted) {
        setState(() {
          _lots = reset ? res.items : [..._lots, ...res.items];
          _lotsPage = nextPage;
          _lotsHasMore = res.hasMore;
        });
      }
    } catch (e) {
      if (mounted && reset) setState(() => _lotsError = e.toString());
    } finally {
      if (mounted) {
        setState(() {
          _lotsLoading = false;
          _lotsLoadingMore = false;
        });
      }
    }
  }

  Future<void> _openCreateLotDialog() async {
    final business = context.read<AuthBloc>().state.primaryBusiness;
    if (business == null) return;
    if (_products.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Add a product first before generating QRs.')),
      );
      return;
    }

    Product selectedProduct = _products.first;
    final qtyCtrl = TextEditingController(text: '50');
    final ptsCtrl = TextEditingController(
      text: selectedProduct.rewardPoints > 0
          ? selectedProduct.rewardPoints.toString()
          : '10',
    );
    final notesCtrl = TextEditingController();
    DateTime? expiresAt;
    bool generating = false;

    final created = await showDialog<RewardQrLot>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Generate QR Code Lot'),
          content: SizedBox(
            width: 400,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<Product>(
                    initialValue: selectedProduct,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Product'),
                    items: _products
                        .map(
                          (p) => DropdownMenuItem(
                            value: p,
                            child: Text(
                              p.formattedDisplayName,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (p) {
                      if (p == null) return;
                      setDialogState(() {
                        selectedProduct = p;
                        if (p.rewardPoints > 0) {
                          ptsCtrl.text = p.rewardPoints.toString();
                        }
                      });
                    },
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: qtyCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: 'Quantity (1 – 5,000)',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: ptsCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: 'Points per QR Scan',
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          expiresAt == null
                              ? 'Expiry Date (Optional)'
                              : 'Expires: ${DateFormat('dd MMM yyyy').format(expiresAt!)}',
                          style: Theme.of(ctx).textTheme.bodyMedium,
                        ),
                      ),
                      TextButton(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate:
                                DateTime.now().add(const Duration(days: 180)),
                            firstDate:
                                DateTime.now().add(const Duration(days: 1)),
                            lastDate:
                                DateTime.now().add(const Duration(days: 3650)),
                          );
                          if (picked != null) {
                            setDialogState(() => expiresAt = picked);
                          }
                        },
                        child: Text(expiresAt == null ? 'Set' : 'Change'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: notesCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Lot Notes (Optional)',
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: generating ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: generating
                  ? null
                  : () async {
                      final qty = int.tryParse(qtyCtrl.text.trim()) ?? 0;
                      final pts = int.tryParse(ptsCtrl.text.trim()) ?? 0;
                      if (qty < 1 || qty > 5000 || pts < 1) {
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          const SnackBar(
                            content: Text('Enter valid quantity (1-5000) & points (>0).'),
                          ),
                        );
                        return;
                      }
                      setDialogState(() => generating = true);
                      try {
                        final lot = await _rewardRepo.generateQrLot(
                          businessId: business.id,
                          productId: selectedProduct.id,
                          quantity: qty,
                          points: pts,
                          expiresAt: expiresAt,
                          notes: notesCtrl.text,
                        );
                        if (ctx.mounted) Navigator.pop(ctx, lot);
                      } catch (e) {
                        setDialogState(() => generating = false);
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            SnackBar(content: Text(e.toString())),
                          );
                        }
                      }
                    },
              child: Text(generating ? 'Generating...' : 'Generate'),
            ),
          ],
        ),
      ),
    );

    qtyCtrl.dispose();
    ptsCtrl.dispose();
    notesCtrl.dispose();

    if (created != null && mounted) {
      await _loadLots(reset: true);
      if (mounted) {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => RewardLotDetailPage(
              lot: created,
              businessName: business.businessName,
            ),
          ),
        );
      }
    }
  }

  void _openClaimDetail(RewardClaim claim) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Reward Scan Request',
                    style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                ),
                StatusBadge(
                  label: claim.status.label,
                  color: _claimColor(claim.status),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _DetailRow('Carpenter', claim.carpenterName ?? 'Carpenter'),
            if (claim.carpenterMobile != null)
              _DetailRow('Mobile', claim.carpenterMobile!),
            _DetailRow('Product', claim.formattedProductDisplayName),
            _DetailRow('Points', '+${claim.points} pts'),
            if (claim.lotCode != null) _DetailRow('Lot ID', claim.lotCode!),
            if (claim.qrToken != null) _DetailRow('QR Token', claim.qrToken!),
            if (claim.createdAt != null)
              _DetailRow(
                'Scanned At',
                DateFormat('dd MMM yyyy, hh:mm a')
                    .format(claim.createdAt!.toLocal()),
              ),
            if (claim.status == RewardClaimStatus.pending) ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () async {
                        Navigator.pop(ctx);
                        await _rewardRepo.reviewClaim(
                          claimId: claim.id,
                          approve: false,
                        );
                        _loadRequests(reset: true);
                      },
                      child: const Text('Reject'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: () async {
                        Navigator.pop(ctx);
                        await _rewardRepo.reviewClaim(
                          claimId: claim.id,
                          approve: true,
                        );
                        _loadRequests(reset: true);
                      },
                      child: const Text('Approve'),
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

  void _openRedemptionDetail(RewardRedemption item) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Redemption Request',
                    style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                ),
                StatusBadge(
                  label: item.status.label,
                  color: _redemptionColor(item.status),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _DetailRow('Carpenter', item.carpenterName ?? 'Carpenter'),
            if (item.carpenterMobile != null)
              _DetailRow('Mobile', item.carpenterMobile!),
            _DetailRow('Points', '${item.points} pts'),
            _DetailRow('Payout Value', '₹${item.rupeesAmount.toStringAsFixed(2)}'),
            if (item.notes != null) _DetailRow('Notes', item.notes!),
            if (item.status == RewardRedemptionStatus.pending ||
                item.status == RewardRedemptionStatus.approved) ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () async {
                        Navigator.pop(ctx);
                        await _rewardRepo.reviewRedemption(
                          redemptionId: item.id,
                          status: RewardRedemptionStatus.rejected,
                        );
                        _loadRequests(reset: true);
                      },
                      child: const Text('Reject & Refund'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: () async {
                        Navigator.pop(ctx);
                        await _rewardRepo.reviewRedemption(
                          redemptionId: item.id,
                          status: RewardRedemptionStatus.paid,
                        );
                        _loadRequests(reset: true);
                      },
                      child: const Text('Mark Paid'),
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

  Color _claimColor(RewardClaimStatus s) => switch (s) {
        RewardClaimStatus.approved => Colors.green,
        RewardClaimStatus.pending => Colors.orange,
        RewardClaimStatus.rejected => Colors.red,
      };

  Color _redemptionColor(RewardRedemptionStatus s) => switch (s) {
        RewardRedemptionStatus.paid => Colors.green,
        RewardRedemptionStatus.approved => Colors.blue,
        RewardRedemptionStatus.pending => Colors.orange,
        RewardRedemptionStatus.rejected => Colors.red,
      };

  @override
  Widget build(BuildContext context) {
    final business = context.watch<AuthBloc>().state.primaryBusiness;

    return Scaffold(
      appBar: AppBar(
        leading: const ProfileAvatarButton(),
        title: const Text('Rewards'),
      ),
      floatingActionButton: _section == _MfgRewardSection.lots
          ? FloatingActionButton.extended(
              heroTag: 'manufacturer_rewards_lots_fab',
              onPressed: _openCreateLotDialog,
              icon: const Icon(Icons.qr_code_2),
              label: const Text('Generate QRs'),
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<_MfgRewardSection>(
                segments: const [
                  ButtonSegment(
                    value: _MfgRewardSection.requests,
                    label: Text('Requests'),
                  ),
                  ButtonSegment(
                    value: _MfgRewardSection.lots,
                    label: Text('QR Lots'),
                  ),
                  ButtonSegment(
                    value: _MfgRewardSection.investigate,
                    label: Text('Lookup'),
                  ),
                ],
                selected: {_section},
                onSelectionChanged: (sel) =>
                    setState(() => _section = sel.first),
              ),
            ),
          ),
          Expanded(
            child: switch (_section) {
              _MfgRewardSection.requests => _buildRequestsView(),
              _MfgRewardSection.lots => _buildLotsView(business),
              _MfgRewardSection.investigate => _buildInvestigateView(business),
            },
          ),
        ],
      ),
    );
  }

  Future<void> _openCarpenterFilterSheet() async {
    final business = context.read<AuthBloc>().state.primaryBusiness;
    if (business == null) return;

    final result = await showModalBottomSheet<_CarpenterFilterSelection>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _CarpenterFilterSheet(
        businessId: business.id,
        businessRepo: _businessRepo,
        selectedCarpenterId: _selectedCarpenterId,
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      _selectedCarpenterId = result.carpenterId;
      _selectedCarpenterName = result.carpenterName;
    });
    _loadRequests(reset: true);
  }

  Widget _buildRequestsView() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(
            children: [
              ChoiceChip(
                label: const Text('QR Scans'),
                selected: !_showRedemptions,
                onSelected: (_) {
                  setState(() => _showRedemptions = false);
                  _loadRequests(reset: true);
                },
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: const Text('Redemptions'),
                selected: _showRedemptions,
                onSelected: (_) {
                  setState(() => _showRedemptions = true);
                  _loadRequests(reset: true);
                },
              ),
              const Spacer(),
              if (_selectedCarpenterId != null)
                Flexible(
                  child: InputChip(
                    avatar: const Icon(Icons.person_outline, size: 16),
                    label: Text(
                      _selectedCarpenterName ?? 'Carpenter',
                      overflow: TextOverflow.ellipsis,
                    ),
                    onPressed: _openCarpenterFilterSheet,
                    onDeleted: () {
                      setState(() {
                        _selectedCarpenterId = null;
                        _selectedCarpenterName = null;
                      });
                      _loadRequests(reset: true);
                    },
                  ),
                )
              else
                ActionChip(
                  avatar: const Icon(Icons.person_search_outlined, size: 16),
                  label: const Text('Carpenter'),
                  onPressed: _openCarpenterFilterSheet,
                ),
            ],
          ),
        ),
        Expanded(
          child: _reqLoading
              ? const Center(child: CircularProgressIndicator())
              : _reqError != null
                  ? EmptyStateView(
                      icon: Icons.error_outline,
                      title: 'Could not load requests',
                      subtitle: _reqError!,
                      action: FilledButton(
                        onPressed: () => _loadRequests(reset: true),
                        child: const Text('Retry'),
                      ),
                    )
                  : _showRedemptions
                      ? PaginatedListView<RewardRedemption>(
                          items: _redemptions,
                          hasMore: _reqHasMore,
                          isLoadingMore: _reqLoadingMore,
                          onLoadMore: () => _loadRequests(reset: false),
                          onRefresh: () => _loadRequests(reset: true),
                          emptyWidget: const EmptyStateView(
                            icon: Icons.stars_outlined,
                            title: 'No redemption requests yet',
                            subtitle:
                                'Carpenter QR scans and payout requests will appear here.',
                          ),
                          itemBuilder: (context, r, index) => Card(
                            margin: EdgeInsets.zero,
                            child: ListTile(
                              onTap: () => _openRedemptionDetail(r),
                              title: Text(
                                r.carpenterName ?? 'Carpenter',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                '${r.points} pts • ₹${r.rupeesAmount.toStringAsFixed(2)}',
                              ),
                              trailing: StatusBadge(
                                label: r.status.label,
                                color: _redemptionColor(r.status),
                              ),
                            ),
                          ),
                        )
                      : PaginatedListView<RewardClaim>(
                          items: _claims,
                          hasMore: _reqHasMore,
                          isLoadingMore: _reqLoadingMore,
                          onLoadMore: () => _loadRequests(reset: false),
                          onRefresh: () => _loadRequests(reset: true),
                          emptyWidget: const EmptyStateView(
                            icon: Icons.stars_outlined,
                            title: 'No QR scan requests yet',
                            subtitle:
                                'Carpenter QR scans and payout requests will appear here.',
                          ),
                          itemBuilder: (context, c, index) => Card(
                            margin: EdgeInsets.zero,
                            child: ListTile(
                              onTap: () => _openClaimDetail(c),
                              title: Text(
                                c.carpenterName ?? 'Carpenter',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                '${c.formattedProductDisplayName} • +${c.points} pts',
                              ),
                              trailing: StatusBadge(
                                label: c.status.label,
                                color: _claimColor(c.status),
                              ),
                            ),
                          ),
                        ),
        ),
      ],
    );
  }

  Widget _buildLotsView(Business? business) {
    if (_lotsLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_lotsError != null) {
      return EmptyStateView(
        icon: Icons.error_outline,
        title: 'Could not load QR lots',
        subtitle: _lotsError!,
        action: FilledButton(
          onPressed: () => _loadLots(reset: true),
          child: const Text('Retry'),
        ),
      );
    }

    return PaginatedListView<RewardQrLot>(
      items: _lots,
      hasMore: _lotsHasMore,
      isLoadingMore: _lotsLoadingMore,
      onLoadMore: () => _loadLots(reset: false),
      onRefresh: () => _loadLots(reset: true),
      emptyWidget: EmptyStateView(
        icon: Icons.qr_code_2,
        title: 'No QR lots generated yet',
        subtitle:
            'Generate a QR lot for a product to print stickers or export CSV.',
        action: FilledButton.icon(
          onPressed: _openCreateLotDialog,
          icon: const Icon(Icons.qr_code_2),
          label: const Text('Generate QR Lot'),
        ),
      ),
      itemBuilder: (context, lot, index) {
        return Card(
          margin: EdgeInsets.zero,
          child: ListTile(
            onTap: business == null
                ? null
                : () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => RewardLotDetailPage(
                          lot: lot,
                          businessName: business.businessName,
                        ),
                      ),
                    );
                    _loadLots(reset: true);
                  },
            leading: const CircleAvatar(child: Icon(Icons.qr_code_2)),
            title: Text(
              '${lot.lotCode} • ${lot.formattedProductDisplayName}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              '${lot.quantity} QRs • ${lot.points} pts each'
              '${lot.expiresAt != null ? ' • Exp ${DateFormat('dd MMM yyyy').format(lot.expiresAt!.toLocal())}' : ''}',
            ),
            trailing: StatusBadge(
              label: lot.status.label,
              color: lot.status == RewardQrStatus.active
                  ? Colors.green
                  : Colors.red,
            ),
          ),
        );
      },
    );
  }

  Future<void> _investigateQr([String? rawOverride]) async {
    final business = context.read<AuthBloc>().state.primaryBusiness;
    if (business == null) return;

    final raw = (rawOverride ?? _qrLookupCtrl.text).trim();
    final extracted = DeepLinkNormalizer.extractRewardTokenFromRaw(raw);
    final query = (extracted ?? raw).trim();

    if (query.length < 4) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter at least 4 characters of the QR code token.'),
        ),
      );
      return;
    }

    setState(() {
      _lookupLoading = true;
      _lookupSearched = true;
      _lookupError = null;
    });

    try {
      final res = await _rewardRepo.investigateRewardQr(
        businessId: business.id,
        query: query,
      );
      if (mounted) {
        setState(() => _lookupResults = res);
      }
    } on AppFailure catch (e) {
      if (mounted) setState(() => _lookupError = e.message);
    } catch (e) {
      if (mounted) setState(() => _lookupError = e.toString());
    } finally {
      if (mounted) setState(() => _lookupLoading = false);
    }
  }

  Future<void> _scanQrForInvestigation() async {
    final raw = await context.push<String>(
      QrScannerLauncher.routePath,
      extra: const QrScannerArgs(
        title: 'Scan QR to Investigate',
        returnRaw: true,
      ),
    );
    if (raw == null || !mounted) return;
    final token = DeepLinkNormalizer.extractRewardTokenFromRaw(raw) ?? raw;
    _qrLookupCtrl.text = token.trim();
    await _investigateQr(token);
  }

  Widget _buildInvestigateView(Business? business) {
    final theme = Theme.of(context);
    final dateFmt = DateFormat('dd MMM yyyy, hh:mm a');

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Investigate Single QR Code',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Type the printed code from any QR sticker (or scan it) to inspect its status, lot, product, and claimant Carpenter.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _qrLookupCtrl,
                        textInputAction: TextInputAction.search,
                        onSubmitted: (_) => _investigateQr(),
                        decoration: InputDecoration(
                          labelText: 'QR Code Token',
                          hintText: 'e.g. a1b2c3d4...',
                          prefixIcon: const Icon(Icons.search),
                          suffixIcon: _qrLookupCtrl.text.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.close),
                                  onPressed: () {
                                    setState(() {
                                      _qrLookupCtrl.clear();
                                      _lookupResults = const [];
                                      _lookupSearched = false;
                                      _lookupError = null;
                                    });
                                  },
                                )
                              : null,
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filledTonal(
                      tooltip: 'Scan QR with Camera',
                      onPressed: _scanQrForInvestigation,
                      icon: const Icon(Icons.qr_code_scanner),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _lookupLoading ? null : _investigateQr,
                    icon: const Icon(Icons.manage_search),
                    label: Text(
                      _lookupLoading ? 'Searching...' : 'Investigate QR',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (_lookupLoading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 32),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_lookupError != null)
          EmptyStateView(
            icon: Icons.error_outline,
            title: 'QR Lookup Failed',
            subtitle: _lookupError,
            action: OutlinedButton(
              onPressed: _investigateQr,
              child: const Text('Retry'),
            ),
          )
        else if (_lookupSearched && _lookupResults.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: EmptyStateView(
              icon: Icons.qr_code_2,
              title: 'No matching QR code found',
              subtitle:
                  'Check the code characters printed below the QR sticker and try again.',
            ),
          )
        else
          ..._lookupResults.map((item) {
            final carp = item.carpenterProfile;
            final statusLabel = item.isClaimed
                ? 'Claimed${item.claimStatus != null ? ' (${item.claimStatus!.label})' : ''}'
                : item.qrStatus.label;
            final statusColor = item.isClaimed
                ? Colors.blue
                : item.qrStatus == RewardQrStatus.active
                    ? Colors.green
                    : theme.colorScheme.error;

            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.qr_code_2, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: SelectableText(
                            item.token,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        StatusBadge(
                          label: statusLabel,
                          color: statusColor,
                        ),
                      ],
                    ),
                    const Divider(height: 18),
                    _DetailRow('Product', item.formattedProductDisplayName),
                    _DetailRow(
                      'Lot',
                      '${item.lotCode} (${item.lotStatus.label})',
                    ),
                    _DetailRow(
                      'Points',
                      '${item.claimPoints ?? item.lotPoints} pts',
                    ),
                    if (item.lotExpiresAt != null)
                      _DetailRow(
                        'Lot Expiry',
                        DateFormat('dd MMM yyyy')
                            .format(item.lotExpiresAt!.toLocal()),
                      ),
                    if (item.claimedAt != null)
                      _DetailRow(
                        'Claimed At',
                        dateFmt.format(item.claimedAt!.toLocal()),
                      ),
                    if (carp != null) ...[
                      const SizedBox(height: 10),
                      InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => _navigator.openMemberDetail(
                          context,
                          member: NetworkMemberItem(profile: carp),
                        ),
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.secondaryContainer
                                .withValues(alpha: 0.45),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: theme.colorScheme.outlineVariant,
                            ),
                          ),
                          child: Row(
                            children: [
                              UserAvatar(
                                name: carp.fullName,
                                photoUrl: carp.photoUrl,
                                radius: 20,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Claimed by ${carp.fullName}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    if (carp.mobile.isNotEmpty)
                                      Text(
                                        carp.mobile,
                                        style: theme.textTheme.bodySmall,
                                      ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Earned: ${item.carpenterLifetimeEarnedPoints} pts • '
                                      'Available: ${item.carpenterAvailablePoints} pts • '
                                      'Redeemed: ${item.carpenterLifetimeRedeemedPoints} pts',
                                      style:
                                          theme.textTheme.labelSmall?.copyWith(
                                        color:
                                            theme.colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(Icons.chevron_right),
                            ],
                          ),
                        ),
                      ),
                    ] else if (business != null &&
                        item.qrStatus == RewardQrStatus.active) ...[
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          onPressed: () async {
                            try {
                              await _rewardRepo.revokeQrCode(
                                businessId: business.id,
                                qrCodeId: item.qrCodeId,
                              );
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('QR code deactivated.'),
                                  ),
                                );
                                _investigateQr();
                              }
                            } on AppFailure catch (e) {
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text(e.message)),
                                );
                              }
                            }
                          },
                          icon: Icon(
                            Icons.block_outlined,
                            size: 18,
                            color: theme.colorScheme.error,
                          ),
                          label: Text(
                            'Deactivate QR',
                            style: TextStyle(color: theme.colorScheme.error),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }
}

class _CarpenterFilterSelection {
  const _CarpenterFilterSelection({this.carpenterId, this.carpenterName});

  final String? carpenterId;
  final String? carpenterName;
}

class _CarpenterFilterSheet extends StatefulWidget {
  const _CarpenterFilterSheet({
    required this.businessId,
    required this.businessRepo,
    required this.selectedCarpenterId,
  });

  final String businessId;
  final BusinessRepository businessRepo;
  final String? selectedCarpenterId;

  @override
  State<_CarpenterFilterSheet> createState() => _CarpenterFilterSheetState();
}

class _CarpenterFilterSheetState extends State<_CarpenterFilterSheet> {
  final _searchCtrl = TextEditingController();
  Timer? _debounce;

  List<NetworkMemberItem> _results = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _search('');
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (mounted) _search(value.trim());
    });
  }

  Future<void> _search(String query) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await widget.businessRepo.getNetworkMembersForManufacturer(
        manufacturerBusinessId: widget.businessId,
        includeDistributors: false,
        includeDealers: false,
        includeCarpenters: true,
        searchQuery: query.isEmpty ? null : query,
        page: 0,
        pageSize: 25,
      );
      if (mounted) {
        setState(() => _results = page.items);
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, bottomInset + 16),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.6,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Filter by Carpenter',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _searchCtrl,
              autofocus: true,
              decoration: InputDecoration(
                hintText: 'Search carpenter name or mobile...',
                prefixIcon: const Icon(Icons.search),
                isDense: true,
                suffixIcon: _searchCtrl.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() {});
                          _search('');
                        },
                      )
                    : null,
              ),
              onChanged: (v) {
                setState(() {});
                _onQueryChanged(v);
              },
            ),
            const SizedBox(height: 8),
            ListTile(
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              leading: const CircleAvatar(
                radius: 16,
                child: Icon(Icons.groups_outlined, size: 18),
              ),
              title: const Text(
                'All Carpenters',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              trailing: widget.selectedCarpenterId == null
                  ? Icon(Icons.check, color: theme.colorScheme.primary)
                  : null,
              onTap: () => Navigator.of(context).pop(
                const _CarpenterFilterSelection(),
              ),
            ),
            const Divider(height: 8),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? Center(
                          child: Text(
                            _error!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.error,
                            ),
                          ),
                        )
                      : _results.isEmpty
                          ? Center(
                              child: Text(
                                'No matching carpenters found.',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            )
                          : ListView.builder(
                              itemCount: _results.length,
                              itemBuilder: (context, index) {
                                final item = _results[index];
                                final user = item.profile;
                                final isSelected =
                                    user.id == widget.selectedCarpenterId;
                                return ListTile(
                                  dense: true,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                  ),
                                  leading: UserAvatar(
                                    name: user.fullName,
                                    photoUrl: user.photoUrl,
                                    radius: 16,
                                  ),
                                  title: Text(
                                    user.fullName,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  subtitle: user.mobile.isNotEmpty
                                      ? Text(user.mobile)
                                      : null,
                                  trailing: isSelected
                                      ? Icon(
                                          Icons.check,
                                          color: theme.colorScheme.primary,
                                        )
                                      : null,
                                  onTap: () => Navigator.of(context).pop(
                                    _CarpenterFilterSelection(
                                      carpenterId: user.id,
                                      carpenterName: user.fullName,
                                    ),
                                  ),
                                );
                              },
                            ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}
