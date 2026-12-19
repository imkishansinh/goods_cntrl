import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../app/di/injection.dart';
import '../../../core/errors/failures.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../../../core/widgets/paginated_list_view.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../domain/models/reward.dart';
import '../../../data/repositories/reward_repository.dart';
import '../utils/reward_qr_exporter.dart';

class RewardLotDetailPage extends StatefulWidget {
  const RewardLotDetailPage({
    super.key,
    required this.lot,
    required this.businessName,
  });

  final RewardQrLot lot;
  final String businessName;

  @override
  State<RewardLotDetailPage> createState() => _RewardLotDetailPageState();
}

class _RewardLotDetailPageState extends State<RewardLotDetailPage> {
  final _rewardRepo = getIt<RewardRepository>();

  late RewardQrLot _lot;
  List<RewardQrCode> _codes = const [];
  int _page = 0;
  bool _hasMore = false;
  bool _loading = true;
  bool _loadingMore = false;
  bool _exporting = false;
  bool _revoking = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _lot = widget.lot;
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
      final res = await _rewardRepo.getLotQrCodesPage(
        lotId: _lot.id,
        page: nextPage,
      );
      if (mounted) {
        setState(() {
          _codes = reset ? res.items : [..._codes, ...res.items];
          _page = nextPage;
          _hasMore = res.hasMore;
        });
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

  Future<void> _export({required bool asPdf}) async {
    setState(() => _exporting = true);
    try {
      final allCodes = await _rewardRepo.getAllLotQrCodesForExport(_lot.id);
      if (asPdf) {
        await RewardQrExporter.exportLotPdf(
          lot: _lot,
          codes: allCodes,
          businessName: widget.businessName,
        );
      } else {
        await RewardQrExporter.exportLotCsv(lot: _lot, codes: allCodes);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Export failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _revokeLot() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Deactivate Entire Lot?'),
        content: Text(
          'All unclaimed QR codes in ${_lot.lotCode} will stop working immediately. Already-claimed points remain unaffected.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Deactivate Lot'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _revoking = true);
    try {
      await _rewardRepo.revokeLot(
        businessId: _lot.manufacturerBusinessId,
        lotId: _lot.id,
      );
      if (mounted) {
        setState(() {
          _lot = RewardQrLot(
            id: _lot.id,
            lotCode: _lot.lotCode,
            manufacturerBusinessId: _lot.manufacturerBusinessId,
            productId: _lot.productId,
            points: _lot.points,
            quantity: _lot.quantity,
            status: RewardQrStatus.revoked,
            expiresAt: _lot.expiresAt,
            notes: _lot.notes,
            productName: _lot.productName,
            productSku: _lot.productSku,
            productFinishingCode: _lot.productFinishingCode,
            productDimension: _lot.productDimension,
            productThickness: _lot.productThickness,
            claimedCount: _lot.claimedCount,
            createdAt: _lot.createdAt,
          );
        });
        _load(reset: true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Lot deactivated.')),
        );
      }
    } on AppFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } finally {
      if (mounted) setState(() => _revoking = false);
    }
  }

  Future<void> _revokeSingleCode(RewardQrCode code) async {
    try {
      await _rewardRepo.revokeQrCode(
        businessId: _lot.manufacturerBusinessId,
        qrCodeId: code.id,
      );
      if (mounted) {
        _load(reset: true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('QR code deactivated.')),
        );
      }
    } on AppFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    }
  }

  void _showQrPreview(RewardQrCode code) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _lot.formattedProductDisplayName,
                  style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                Container(
                  width: 224,
                  height: 224,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: QrImageView(
                    data: code.qrUrl,
                    version: QrVersions.auto,
                    size: 200,
                    backgroundColor: Colors.white,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  '${_lot.points} Points • ${_lot.lotCode}',
                  style: Theme.of(ctx).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const SizedBox(height: 4),
                SelectableText(
                  code.token,
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (!code.isClaimed && code.status == RewardQrStatus.active)
                      TextButton(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _revokeSingleCode(code);
                        },
                        child: Text(
                          'Deactivate',
                          style: TextStyle(color: Theme.of(ctx).colorScheme.error),
                        ),
                      ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Close'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final expiryText = _lot.expiresAt != null
        ? DateFormat('dd MMM yyyy').format(_lot.expiresAt!.toLocal())
        : 'No expiry';

    return Scaffold(
      appBar: AppBar(
        title: Text(_lot.lotCode),
        actions: [
          if (_lot.status == RewardQrStatus.active)
            IconButton(
              tooltip: 'Deactivate Lot',
              onPressed: _revoking ? null : _revokeLot,
              icon: Icon(
                Icons.block_outlined,
                color: theme.colorScheme.error,
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _lot.formattedProductDisplayName,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        StatusBadge(
                          label: _lot.status.label,
                          color: _lot.status == RewardQrStatus.active
                              ? Colors.green
                              : theme.colorScheme.error,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${_lot.quantity} QR codes • ${_lot.points} pts each • $expiryText',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed:
                                _exporting ? null : () => _export(asPdf: true),
                            icon: const Icon(Icons.picture_as_pdf_outlined),
                            label: Text(_exporting ? 'Preparing...' : 'Export PDF'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed:
                                _exporting ? null : () => _export(asPdf: false),
                            icon: const Icon(Icons.table_chart_outlined),
                            label: const Text('Export CSV'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? EmptyStateView(
                        icon: Icons.error_outline,
                        title: 'Could not load QR codes',
                        subtitle: _error!,
                        action: FilledButton(
                          onPressed: () => _load(reset: true),
                          child: const Text('Retry'),
                        ),
                      )
                    : PaginatedListView<RewardQrCode>(
                        items: _codes,
                        hasMore: _hasMore,
                        isLoadingMore: _loadingMore,
                        onLoadMore: () => _load(reset: false),
                        onRefresh: () => _load(reset: true),
                        emptyWidget: const EmptyStateView(
                          icon: Icons.qr_code_2,
                          title: 'No QR codes in this lot',
                        ),
                        itemBuilder: (context, code, index) {
                          final statusLabel = code.isClaimed
                              ? 'Claimed'
                              : code.status.label;
                          final statusColor = code.isClaimed
                              ? Colors.blue
                              : code.status == RewardQrStatus.active
                                  ? Colors.green
                                  : theme.colorScheme.error;
                          return Card(
                            margin: EdgeInsets.zero,
                            child: ListTile(
                              onTap: () => _showQrPreview(code),
                              leading: const Icon(Icons.qr_code_2),
                              title: Text(
                                code.token,
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: code.claimedAt != null
                                  ? Text(
                                      'Claimed ${DateFormat('dd MMM, hh:mm a').format(code.claimedAt!.toLocal())}',
                                    )
                                  : null,
                              trailing: StatusBadge(
                                label: statusLabel,
                                color: statusColor,
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
