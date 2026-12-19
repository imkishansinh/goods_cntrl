import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/di/injection.dart';
import '../../../core/errors/failures.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../../../core/widgets/paginated_list_view.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../data/repositories/reward_repository.dart';
import '../../../domain/models/reward.dart';
import '../launcher/carpenter_history_launchers.dart';

class CarpenterRewardsHistoryPage extends StatefulWidget {
  const CarpenterRewardsHistoryPage({super.key, required this.args});

  final CarpenterRewardsHistoryArgs args;

  @override
  State<CarpenterRewardsHistoryPage> createState() =>
      _CarpenterRewardsHistoryPageState();
}

class _CarpenterRewardsHistoryPageState
    extends State<CarpenterRewardsHistoryPage> {
  final _rewardRepo = getIt<RewardRepository>();

  late bool _showRedemptions;
  bool _changed = false;

  List<RewardClaim> _claims = const [];
  List<RewardRedemption> _redemptions = const [];
  int _page = 0;
  bool _hasMore = false;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _showRedemptions = widget.args.initialShowRedemptions;
    _load(reset: true);
  }

  Future<void> _load({required bool reset}) async {
    if (reset) {
      setState(() {
        _loading = true;
        _error = null;
        _page = 0;
      });
    } else {
      if (_loadingMore || !_hasMore) return;
      setState(() => _loadingMore = true);
    }

    try {
      final nextPage = reset ? 0 : _page + 1;
      if (_showRedemptions) {
        final res = await _rewardRepo.getManufacturerRedemptionsPage(
          businessId: widget.args.manufacturerBusinessId,
          carpenterUserId: widget.args.carpenterUserId,
          page: nextPage,
          pageSize: 20,
        );
        if (mounted) {
          setState(() {
            _redemptions =
                reset ? res.items : [..._redemptions, ...res.items];
            _page = nextPage;
            _hasMore = res.hasMore;
          });
        }
      } else {
        final res = await _rewardRepo.getManufacturerClaimsPage(
          businessId: widget.args.manufacturerBusinessId,
          carpenterUserId: widget.args.carpenterUserId,
          page: nextPage,
          pageSize: 20,
        );
        if (mounted) {
          setState(() {
            _claims = reset ? res.items : [..._claims, ...res.items];
            _page = nextPage;
            _hasMore = res.hasMore;
          });
        }
      }
    } catch (e) {
      if (mounted && reset) setState(() => _error = e.toString());
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadingMore = false;
        });
      }
    }
  }

  Future<void> _markRedemptionPaid(RewardRedemption item) async {
    try {
      await _rewardRepo.reviewRedemption(
        redemptionId: item.id,
        status: RewardRedemptionStatus.paid,
      );
      _changed = true;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Redemption marked as Paid.')),
        );
      }
      await _load(reset: true);
    } on AppFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dateFmt = DateFormat('dd MMM yyyy, hh:mm a');

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        context.pop(CarpenterRewardsHistoryResult(changed: _changed));
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => context.pop(
              CarpenterRewardsHistoryResult(changed: _changed),
            ),
          ),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Reward Claims & Redemptions'),
              Text(
                widget.args.carpenterName,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              tooltip: 'Refresh',
              icon: const Icon(Icons.refresh),
              onPressed: () => _load(reset: true),
            ),
          ],
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
              child: Row(
                children: [
                  ChoiceChip(
                    label: const Text('QR Scans'),
                    selected: !_showRedemptions,
                    onSelected: (_) {
                      if (!_showRedemptions) return;
                      setState(() => _showRedemptions = false);
                      _load(reset: true);
                    },
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('Redemptions'),
                    selected: _showRedemptions,
                    onSelected: (_) {
                      if (_showRedemptions) return;
                      setState(() => _showRedemptions = true);
                      _load(reset: true);
                    },
                  ),
                ],
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? EmptyStateView(
                          icon: Icons.error_outline,
                          title: 'Could not load reward history',
                          subtitle: _error!,
                          action: FilledButton(
                            onPressed: () => _load(reset: true),
                            child: const Text('Retry'),
                          ),
                        )
                      : _showRedemptions
                          ? PaginatedListView<RewardRedemption>(
                              items: _redemptions,
                              hasMore: _hasMore,
                              isLoadingMore: _loadingMore,
                              onRefresh: () => _load(reset: true),
                              onLoadMore: () => _load(reset: false),
                              emptyWidget: const EmptyStateView(
                                icon: Icons.payments_outlined,
                                title: 'No redemptions yet',
                                subtitle:
                                    'No redemption requests from this Carpenter yet.',
                              ),
                              itemBuilder: (context, r, _) => Card(
                                margin: EdgeInsets.zero,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 12,
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              '${r.points} pts • ₹${r.rupeesAmount.toStringAsFixed(2)}',
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                            if (r.notes != null &&
                                                r.notes!.trim().isNotEmpty)
                                              Text(
                                                r.notes!,
                                                style:
                                                    theme.textTheme.bodySmall,
                                              ),
                                            if (r.createdAt != null)
                                              Text(
                                                dateFmt.format(
                                                  r.createdAt!.toLocal(),
                                                ),
                                                style: theme
                                                    .textTheme.labelSmall
                                                    ?.copyWith(
                                                  color: theme.colorScheme
                                                      .onSurfaceVariant,
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                      if (r.status ==
                                              RewardRedemptionStatus.pending ||
                                          r.status ==
                                              RewardRedemptionStatus.approved)
                                        Padding(
                                          padding:
                                              const EdgeInsets.only(right: 6),
                                          child: TextButton(
                                            onPressed: () =>
                                                _markRedemptionPaid(r),
                                            child: const Text('Mark Paid'),
                                          ),
                                        ),
                                      StatusBadge(
                                        label: r.status.label,
                                        color: switch (r.status) {
                                          RewardRedemptionStatus.paid =>
                                            Colors.green,
                                          RewardRedemptionStatus.approved =>
                                            Colors.blue,
                                          RewardRedemptionStatus.pending =>
                                            Colors.orange,
                                          RewardRedemptionStatus.rejected =>
                                            Colors.red,
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            )
                          : PaginatedListView<RewardClaim>(
                              items: _claims,
                              hasMore: _hasMore,
                              isLoadingMore: _loadingMore,
                              onRefresh: () => _load(reset: true),
                              onLoadMore: () => _load(reset: false),
                              emptyWidget: const EmptyStateView(
                                icon: Icons.qr_code_scanner,
                                title: 'No QR scans yet',
                                subtitle:
                                    'No QR scans claimed by this Carpenter yet.',
                              ),
                              itemBuilder: (context, c, _) => Card(
                                margin: EdgeInsets.zero,
                                child: ListTile(
                                  title: Text(
                                    c.formattedProductDisplayName,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  subtitle: Text(
                                    '+${c.points} pts'
                                    '${c.lotCode != null ? ' • ${c.lotCode}' : ''}'
                                    '${c.createdAt != null ? ' • ${dateFmt.format(c.createdAt!.toLocal())}' : ''}',
                                  ),
                                  trailing: StatusBadge(
                                    label: c.status.label,
                                    color: switch (c.status) {
                                      RewardClaimStatus.approved =>
                                        Colors.green,
                                      RewardClaimStatus.pending =>
                                        Colors.orange,
                                      RewardClaimStatus.rejected => Colors.red,
                                    },
                                  ),
                                ),
                              ),
                            ),
            ),
          ],
        ),
      ),
    );
  }
}
