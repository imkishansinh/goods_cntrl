import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/di/injection.dart';
import '../../../app/router/deep_link_normalizer.dart';
import '../../../core/errors/failures.dart';
import '../../../core/widgets/empty_state_view.dart';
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
  final _scrollCtrl = ScrollController();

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
    _scrollCtrl.addListener(_onScroll);
    _loadAll(reset: true);
  }

  @override
  void dispose() {
    _scrollCtrl.removeListener(_onScroll);
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_hasMore || _loadingMore || _loading) return;
    if (!_scrollCtrl.hasClients) return;
    final maxExtent = _scrollCtrl.position.maxScrollExtent;
    final current = _scrollCtrl.position.pixels;
    if (maxExtent - current <= 240) {
      _loadAll(reset: false);
    }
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

  String _formatInr(double amount) {
    final fmt = amount % 1 == 0
        ? NumberFormat('#,##0', 'en_IN')
        : NumberFormat('#,##0.00', 'en_IN');
    return '₹${fmt.format(amount)}';
  }

  String _ruleTextFor(CarpenterRewardBalance b) {
    final cfg = b.config;
    if (cfg == null) {
      return 'Redemption currently unavailable';
    } else if (!cfg.isEnabled) {
      return 'Reward program is currently paused';
    } else if (b.availablePoints < cfg.minRedeemPoints) {
      final needed = cfg.minRedeemPoints - b.availablePoints;
      return 'Need $needed more pts (Min ${cfg.minRedeemPoints} • Max ${cfg.maxRedeemPoints})';
    } else {
      return 'Min ${cfg.minRedeemPoints} • Max ${cfg.maxRedeemPoints} pts/request';
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasMultipleManufacturers = _balances.length > 1;
    final singleBalance = _balances.length == 1 ? _balances.first : null;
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
                    controller: _scrollCtrl,
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                    children: [
                      if (!hasMultipleManufacturers) ...[
                        Card(
                          color: theme.colorScheme.primaryContainer,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Earned So Far',
                                            style: theme.textTheme.labelMedium
                                                ?.copyWith(
                                              color: theme.colorScheme
                                                  .onPrimaryContainer,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.baseline,
                                            textBaseline:
                                                TextBaseline.alphabetic,
                                            children: [
                                              Text(
                                                singleBalance
                                                            ?.lifetimeEarnedRupees !=
                                                        null
                                                    ? _formatInr(
                                                        singleBalance!
                                                            .lifetimeEarnedRupees!,
                                                      )
                                                    : '₹0',
                                                style: theme
                                                    .textTheme.headlineSmall
                                                    ?.copyWith(
                                                  fontWeight: FontWeight.bold,
                                                  color: theme.colorScheme
                                                      .onPrimaryContainer,
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              Text(
                                                '$totalLifetimeEarned pts',
                                                style: theme
                                                    .textTheme.labelSmall
                                                    ?.copyWith(
                                                  color: theme.colorScheme
                                                      .onPrimaryContainer
                                                      .withValues(alpha: 0.78),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (singleBalance != null)
                                      FilledButton(
                                        style: FilledButton.styleFrom(
                                          minimumSize: const Size(64, 38),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 16,
                                          ),
                                        ),
                                        onPressed: singleBalance.canRedeem
                                            ? () =>
                                                _openRedeemDialog(singleBalance)
                                            : null,
                                        child: const Text('Redeem'),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Divider(
                                  height: 1,
                                  color: theme.colorScheme.onPrimaryContainer
                                      .withValues(alpha: 0.2),
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Expanded(
                                      child: _MoneyPointsStat(
                                        label: 'Available',
                                        moneyText:
                                            singleBalance?.availableRupees !=
                                                    null
                                                ? _formatInr(
                                                    singleBalance!
                                                        .availableRupees!,
                                                  )
                                                : '₹0',
                                        pointsText: '$totalPoints pts',
                                        foregroundColor: theme
                                            .colorScheme.onPrimaryContainer,
                                      ),
                                    ),
                                    Expanded(
                                      child: _MoneyPointsStat(
                                        label: 'Redeemed',
                                        moneyText: singleBalance
                                                    ?.lifetimeRedeemedRupees !=
                                                null
                                            ? _formatInr(
                                                singleBalance!
                                                    .lifetimeRedeemedRupees!,
                                              )
                                            : '₹0',
                                        pointsText:
                                            '$totalLifetimeRedeemed pts',
                                        foregroundColor: theme
                                            .colorScheme.onPrimaryContainer,
                                      ),
                                    ),
                                  ],
                                ),
                                if (singleBalance != null) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    _ruleTextFor(singleBalance),
                                    style:
                                        theme.textTheme.labelSmall?.copyWith(
                                      color: singleBalance.canRedeem
                                          ? theme.colorScheme.onPrimaryContainer
                                              .withValues(alpha: 0.8)
                                          : theme.colorScheme.error,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ] else ...[
                        Text(
                          'Balances by Manufacturer',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ..._balances.map(
                          (b) {
                            final ruleText = _ruleTextFor(b);
                            return Card(
                              margin: const EdgeInsets.only(bottom: 8),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 12,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            b.manufacturerName ??
                                                'Manufacturer',
                                            style: theme.textTheme.titleSmall
                                                ?.copyWith(
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                        FilledButton.tonal(
                                          style: FilledButton.styleFrom(
                                            minimumSize: const Size(64, 34),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 14,
                                            ),
                                          ),
                                          onPressed: b.canRedeem
                                              ? () => _openRedeemDialog(b)
                                              : null,
                                          child: const Text('Redeem'),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: _MoneyPointsStat(
                                            label: 'Earned',
                                            moneyText:
                                                b.lifetimeEarnedRupees != null
                                                    ? _formatInr(
                                                        b.lifetimeEarnedRupees!,
                                                      )
                                                    : '-',
                                            pointsText:
                                                '${b.lifetimeEarnedPoints} pts',
                                          ),
                                        ),
                                        Expanded(
                                          child: _MoneyPointsStat(
                                            label: 'Available',
                                            moneyText: b.availableRupees != null
                                                ? _formatInr(b.availableRupees!)
                                                : '-',
                                            pointsText:
                                                '${b.availablePoints} pts',
                                          ),
                                        ),
                                        Expanded(
                                          child: _MoneyPointsStat(
                                            label: 'Redeemed',
                                            moneyText:
                                                b.lifetimeRedeemedRupees != null
                                                    ? _formatInr(
                                                        b.lifetimeRedeemedRupees!,
                                                      )
                                                    : '-',
                                            pointsText:
                                                '${b.lifetimeRedeemedPoints} pts',
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      ruleText,
                                      style:
                                          theme.textTheme.labelSmall?.copyWith(
                                        color: b.canRedeem
                                            ? theme.colorScheme.onSurfaceVariant
                                            : theme.colorScheme.error,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                      const SizedBox(height: 12),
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
                      else if (_showRedemptions) ...[
                        for (final r in _redemptions)
                          Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: ListTile(
                              dense: true,
                              title: Text(
                                hasMultipleManufacturers
                                    ? (r.manufacturerName ?? 'Manufacturer')
                                    : '${r.points} pts • ₹${r.rupeesAmount.toStringAsFixed(2)}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                hasMultipleManufacturers
                                    ? '${r.points} pts • ₹${r.rupeesAmount.toStringAsFixed(2)}'
                                    : (r.createdAt != null
                                        ? DateFormat('dd MMM yyyy')
                                            .format(r.createdAt!.toLocal())
                                        : (r.notes ?? '')),
                              ),
                              trailing: StatusBadge(
                                label: r.status.label,
                                color: switch (r.status) {
                                  RewardRedemptionStatus.paid => Colors.green,
                                  RewardRedemptionStatus.approved =>
                                    Colors.blue,
                                  RewardRedemptionStatus.pending =>
                                    Colors.orange,
                                  RewardRedemptionStatus.rejected => Colors.red,
                                },
                              ),
                            ),
                          ),
                      ] else ...[
                        for (final c in _claims)
                          Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: ListTile(
                              dense: true,
                              title: Text(
                                c.formattedProductDisplayName,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                [
                                  if (hasMultipleManufacturers &&
                                      c.manufacturerName != null &&
                                      c.manufacturerName!.isNotEmpty)
                                    c.manufacturerName!,
                                  '+${c.points} pts',
                                  if (c.createdAt != null)
                                    DateFormat('dd MMM')
                                        .format(c.createdAt!.toLocal()),
                                ].join(' • '),
                              ),
                              trailing: StatusBadge(
                                label: c.status.label,
                                color: switch (c.status) {
                                  RewardClaimStatus.approved => Colors.green,
                                  RewardClaimStatus.pending => Colors.orange,
                                  RewardClaimStatus.rejected => Colors.red,
                                },
                              ),
                            ),
                          ),
                      ],
                      if (_loadingMore || _hasMore)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Center(
                            child: _loadingMore
                                ? const SizedBox(
                                    width: 24,
                                    height: 24,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : TextButton(
                                    onPressed: () => _loadAll(reset: false),
                                    child: const Text('Load more'),
                                  ),
                          ),
                        ),
                    ],
                  ),
                ),
    );
  }
}

class _MoneyPointsStat extends StatelessWidget {
  const _MoneyPointsStat({
    required this.label,
    required this.moneyText,
    required this.pointsText,
    this.foregroundColor,
  });

  final String label;
  final String moneyText;
  final String pointsText;
  final Color? foregroundColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primaryColor = foregroundColor ?? theme.colorScheme.onSurface;
    final mutedColor = foregroundColor != null
        ? foregroundColor!.withValues(alpha: 0.78)
        : theme.colorScheme.onSurfaceVariant;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(color: mutedColor),
        ),
        const SizedBox(height: 2),
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              moneyText,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: primaryColor,
              ),
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                pointsText,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(color: mutedColor),
              ),
            ),
          ],
        ),
      ],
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
