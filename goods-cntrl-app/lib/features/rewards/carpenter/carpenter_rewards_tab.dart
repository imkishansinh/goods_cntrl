import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import '../../../data/repositories/reward_repository.dart';
import '../../../domain/models/reward.dart';

class CarpenterRewardsTab extends StatefulWidget {
  const CarpenterRewardsTab({super.key});

  @override
  State<CarpenterRewardsTab> createState() => _CarpenterRewardsTabState();
}

class _CarpenterRewardsTabState extends State<CarpenterRewardsTab> {
  final _rewardRepo = getIt<RewardRepository>();

  List<CarpenterRewardBalance> _balances = const [];
  List<RewardClaim> _claims = const [];
  List<RewardRedemption> _redemptions = const [];
  bool _showRedemptions = false;
  int _page = 0;
  bool _hasMore = false;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadAll(reset: true);
  }

  Future<void> _loadAll({required bool reset}) async {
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
      final balancesFuture =
          reset ? _rewardRepo.getCarpenterBalances() : Future.value(_balances);

      if (_showRedemptions) {
        final results = await Future.wait([
          balancesFuture,
          _rewardRepo.getCarpenterRedemptionsPage(page: nextPage),
        ]);
        final pageRes = results[1] as dynamic;
        if (mounted) {
          setState(() {
            _balances = results[0] as List<CarpenterRewardBalance>;
            _redemptions = reset
                ? pageRes.items as List<RewardRedemption>
                : [..._redemptions, ...(pageRes.items as List<RewardRedemption>)];
            _page = nextPage;
            _hasMore = pageRes.hasMore as bool;
          });
        }
      } else {
        final results = await Future.wait([
          balancesFuture,
          _rewardRepo.getCarpenterClaimsPage(page: nextPage),
        ]);
        final pageRes = results[1] as dynamic;
        if (mounted) {
          setState(() {
            _balances = results[0] as List<CarpenterRewardBalance>;
            _claims = reset
                ? pageRes.items as List<RewardClaim>
                : [..._claims, ...(pageRes.items as List<RewardClaim>)];
            _page = nextPage;
            _hasMore = pageRes.hasMore as bool;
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

  Future<void> _scanRewardQr() async {
    final raw = await context.push<String>(
      QrScannerLauncher.routePath,
      extra: const QrScannerArgs(
        title: 'Scan Reward QR',
        returnRaw: true,
      ),
    );
    if (raw == null || !mounted) return;
    final token = DeepLinkNormalizer.extractRewardTokenFromRaw(raw);
    if (token == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Not a valid GoodsCntrl reward QR code.')),
      );
      return;
    }
    await context.push('/reward/$token');
    if (mounted) _loadAll(reset: true);
  }

  Future<void> _openRedeemDialog(CarpenterRewardBalance balance) async {
    final cfg = balance.config;
    if (cfg == null) return;

    final submitted = await showDialog<bool>(
      context: context,
      builder: (_) => _RedeemPointsDialog(
        balance: balance,
        config: cfg,
        rewardRepo: _rewardRepo,
      ),
    );

    if (submitted == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Redemption request submitted.')),
      );
      _loadAll(reset: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final totalPoints =
        _balances.fold<int>(0, (sum, b) => sum + b.availablePoints);
    final totalLifetimeEarned =
        _balances.fold<int>(0, (sum, b) => sum + b.lifetimeEarnedPoints);
    final totalLifetimeRedeemed =
        _balances.fold<int>(0, (sum, b) => sum + b.lifetimeRedeemedPoints);

    return Scaffold(
      appBar: AppBar(
        leading: const ProfileAvatarButton(),
        title: const Text('Rewards'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'carpenter_rewards_scan_fab',
        onPressed: _scanRewardQr,
        icon: const Icon(Icons.qr_code_scanner),
        label: const Text('Scan QR'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? EmptyStateView(
                  icon: Icons.error_outline,
                  title: 'Could not load rewards',
                  subtitle: _error!,
                  action: FilledButton(
                    onPressed: () => _loadAll(reset: true),
                    child: const Text('Retry'),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: () => _loadAll(reset: true),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                    children: [
                      Card(
                        color: theme.colorScheme.primaryContainer,
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Total Points Earned So Far',
                                          style: theme.textTheme.labelLarge
                                              ?.copyWith(
                                                color: theme.colorScheme
                                                    .onPrimaryContainer,
                                              ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          '$totalLifetimeEarned pts',
                                          style: theme.textTheme.headlineMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.bold,
                                                color: theme.colorScheme
                                                    .onPrimaryContainer,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  FilledButton.icon(
                                    onPressed: _scanRewardQr,
                                    icon: const Icon(Icons.qr_code_scanner),
                                    label: const Text('Scan'),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Divider(
                                height: 1,
                                color: theme.colorScheme.onPrimaryContainer
                                    .withValues(alpha: 0.2),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'Available: $totalPoints pts',
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                            color: theme
                                                .colorScheme.onPrimaryContainer,
                                          ),
                                    ),
                                  ),
                                  Text(
                                    'Redeemed: $totalLifetimeRedeemed pts',
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: theme
                                          .colorScheme.onPrimaryContainer,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (_balances.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        Text(
                          'Balances by Manufacturer',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ..._balances.map(
                          (b) {
                            final cfg = b.config;
                            final String? ruleText;
                            if (cfg == null) {
                              ruleText = 'Redemption currently unavailable';
                            } else if (!cfg.isEnabled) {
                              ruleText = 'Reward program is currently paused';
                            } else if (b.availablePoints < cfg.minRedeemPoints) {
                              final needed =
                                  cfg.minRedeemPoints - b.availablePoints;
                              ruleText =
                                  'Need $needed more pts (Min ${cfg.minRedeemPoints} • Max ${cfg.maxRedeemPoints})';
                            } else {
                              ruleText =
                                  'Min ${cfg.minRedeemPoints} • Max ${cfg.maxRedeemPoints} pts/request';
                            }

                            return Card(
                              margin: const EdgeInsets.only(bottom: 8),
                              child: ListTile(
                                title: Text(
                                  b.manufacturerName ?? 'Manufacturer',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Available: ${b.availablePoints} pts'
                                      '${b.availableRupees != null ? ' (≈ ₹${b.availableRupees!.toStringAsFixed(0)})' : ''}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    Text(
                                      'Earned so far: ${b.lifetimeEarnedPoints} pts • Redeemed: ${b.lifetimeRedeemedPoints} pts',
                                      style: theme.textTheme.bodySmall,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      ruleText,
                                      style: theme.textTheme.bodySmall?.copyWith(
                                        color: b.canRedeem
                                            ? theme.colorScheme.onSurfaceVariant
                                            : theme.colorScheme.error,
                                      ),
                                    ),
                                  ],
                                ),
                                trailing: FilledButton.tonal(
                                  onPressed: b.canRedeem
                                      ? () => _openRedeemDialog(b)
                                      : null,
                                  child: const Text('Redeem'),
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          ChoiceChip(
                            label: const Text('QR Scans'),
                            selected: !_showRedemptions,
                            onSelected: (_) {
                              setState(() => _showRedemptions = false);
                              _loadAll(reset: true);
                            },
                          ),
                          const SizedBox(width: 8),
                          ChoiceChip(
                            label: const Text('Redemptions'),
                            selected: _showRedemptions,
                            onSelected: (_) {
                              setState(() => _showRedemptions = true);
                              _loadAll(reset: true);
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (!_showRedemptions && _claims.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 32),
                          child: EmptyStateView(
                            icon: Icons.qr_code_scanner,
                            title: 'No QR scans yet',
                            subtitle:
                                'Tap Scan QR on any product sticker to earn points.',
                          ),
                        )
                      else if (_showRedemptions && _redemptions.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 32),
                          child: EmptyStateView(
                            icon: Icons.payments_outlined,
                            title: 'No redemptions yet',
                            subtitle:
                                'Redeem your points once you reach a manufacturer’s minimum.',
                          ),
                        )
                      else
                        SizedBox(
                          height: 360,
                          child: _showRedemptions
                              ? PaginatedListView<RewardRedemption>(
                                  items: _redemptions,
                                  hasMore: _hasMore,
                                  isLoadingMore: _loadingMore,
                                  onLoadMore: () => _loadAll(reset: false),
                                  onRefresh: () => _loadAll(reset: true),
                                  emptyWidget: const SizedBox.shrink(),
                                  itemBuilder: (context, r, index) => Card(
                                    margin: EdgeInsets.zero,
                                    child: ListTile(
                                      title: Text(
                                        r.manufacturerName ?? 'Manufacturer',
                                      ),
                                      subtitle: Text(
                                        '${r.points} pts • ₹${r.rupeesAmount.toStringAsFixed(2)}',
                                      ),
                                      trailing: StatusBadge(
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
                                    ),
                                  ),
                                )
                              : PaginatedListView<RewardClaim>(
                                  items: _claims,
                                  hasMore: _hasMore,
                                  isLoadingMore: _loadingMore,
                                  onLoadMore: () => _loadAll(reset: false),
                                  onRefresh: () => _loadAll(reset: true),
                                  emptyWidget: const SizedBox.shrink(),
                                  itemBuilder: (context, c, index) => Card(
                                    margin: EdgeInsets.zero,
                                    child: ListTile(
                                      title: Text(
                                        c.formattedProductDisplayName,
                                      ),
                                      subtitle: Text(
                                        '${c.manufacturerName ?? ''} • +${c.points} pts'
                                        '${c.createdAt != null ? ' • ${DateFormat('dd MMM').format(c.createdAt!.toLocal())}' : ''}',
                                      ),
                                      trailing: StatusBadge(
                                        label: c.status.label,
                                        color: switch (c.status) {
                                          RewardClaimStatus.approved =>
                                            Colors.green,
                                          RewardClaimStatus.pending =>
                                            Colors.orange,
                                          RewardClaimStatus.rejected =>
                                            Colors.red,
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

class _RedeemPointsDialog extends StatefulWidget {
  const _RedeemPointsDialog({
    required this.balance,
    required this.config,
    required this.rewardRepo,
  });

  final CarpenterRewardBalance balance;
  final RewardProgramConfig config;
  final RewardRepository rewardRepo;

  @override
  State<_RedeemPointsDialog> createState() => _RedeemPointsDialogState();
}

class _RedeemPointsDialogState extends State<_RedeemPointsDialog> {
  late final TextEditingController _ptsCtrl;
  final _notesCtrl = TextEditingController();
  bool _submitting = false;

  int get _maxAllowed => widget.balance.availablePoints < widget.config.maxRedeemPoints
      ? widget.balance.availablePoints
      : widget.config.maxRedeemPoints;

  @override
  void initState() {
    super.initState();
    _ptsCtrl = TextEditingController(
      text: widget.config.minRedeemPoints.toString(),
    );
  }

  @override
  void dispose() {
    _ptsCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final pts = int.tryParse(_ptsCtrl.text.trim()) ?? 0;
    if (pts < widget.config.minRedeemPoints || pts > _maxAllowed) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Enter points between ${widget.config.minRedeemPoints} and $_maxAllowed.',
          ),
        ),
      );
      return;
    }

    setState(() => _submitting = true);
    try {
      await widget.rewardRepo.requestRedemption(
        manufacturerBusinessId: widget.balance.manufacturerBusinessId,
        points: pts,
        notes: _notesCtrl.text,
      );
      if (mounted) Navigator.of(context).pop(true);
    } on AppFailure catch (e) {
      if (mounted) {
        setState(() => _submitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _submitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final pts = int.tryParse(_ptsCtrl.text.trim()) ?? 0;
    final rupees = widget.config.pointsToRupees(pts);

    return AlertDialog(
      title: Text('Redeem ${widget.balance.manufacturerName ?? 'Points'}'),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Available: ${widget.balance.availablePoints} pts • '
                'Allowed: ${widget.config.minRedeemPoints}–$_maxAllowed pts',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _ptsCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: 'Points to Redeem',
                  helperText: 'Value: ₹${rupees.toStringAsFixed(2)}',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _notesCtrl,
                decoration: const InputDecoration(
                  labelText: 'UPI / Payout Note (Optional)',
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submitting ? null : _submit,
          child: Text(_submitting ? 'Submitting...' : 'Redeem'),
        ),
      ],
    );
  }
}
