import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

import '../../../app/di/injection.dart';
import '../../../core/errors/failures.dart';
import '../../../core/utils/external_launcher.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../../../core/widgets/goods_cntrl_brand.dart';
import '../../../core/widgets/paginated_list_view.dart';
import '../../../core/widgets/profile_avatar_button.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../data/repositories/auth_repository.dart';
import '../../../data/repositories/business_repository.dart';
import '../../../domain/enums/app_enums.dart';
import '../../../domain/models/business.dart';
import '../../auth/bloc/auth_bloc.dart';
import '../navigation/distributor_navigator.dart';

enum _DistNetworkSection { dealers, carpenters }

class DistributorCarpentersTab extends StatefulWidget {
  const DistributorCarpentersTab({super.key});

  @override
  State<DistributorCarpentersTab> createState() =>
      _DistributorCarpentersTabState();
}

class _DistributorCarpentersTabState extends State<DistributorCarpentersTab> {
  final _businessRepo = getIt<BusinessRepository>();
  final _authRepo = getIt<AuthRepository>();
  final _navigator = getIt<DistributorNavigator>();
  final _dealerSearchCtrl = TextEditingController();
  Timer? _debounce;

  _DistNetworkSection _section = _DistNetworkSection.dealers;

  // Dealers state
  List<NetworkMemberItem> _dealers = const [];
  String _dealerQuery = '';
  int _dealerPage = 0;
  bool _dealerHasMore = false;
  bool _dealerLoading = true;
  bool _dealerLoadingMore = false;
  String? _dealerError;

  // Carpenters state
  List<OrderingCarpenterSummary> _carpenters = const [];
  int _carpPage = 0;
  bool _carpHasMore = false;
  bool _carpLoading = true;
  bool _carpLoadingMore = false;
  String? _carpError;

  @override
  void initState() {
    super.initState();
    _loadDealers(reset: true);
    _loadCarpenters(reset: true);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _dealerSearchCtrl.dispose();
    super.dispose();
  }

  void _onDealerSearchChanged(String value) {
    setState(() => _dealerQuery = value);
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (mounted) _loadDealers(reset: true);
    });
  }

  Future<void> _loadDealers({required bool reset}) async {
    final business = context.read<AuthBloc>().state.primaryBusiness;
    if (business == null) return;

    if (reset) {
      setState(() {
        _dealerLoading = true;
        _dealerError = null;
        _dealerPage = 0;
      });
    } else {
      if (_dealerLoadingMore || !_dealerHasMore) return;
      setState(() => _dealerLoadingMore = true);
    }

    try {
      final nextPage = reset ? 0 : _dealerPage + 1;
      final res = await _businessRepo.getDealersForDistributor(
        distributorBusinessId: business.id,
        searchQuery: _dealerQuery.trim().isEmpty ? null : _dealerQuery.trim(),
        page: nextPage,
      );
      if (mounted) {
        setState(() {
          _dealers = reset ? res.items : [..._dealers, ...res.items];
          _dealerPage = nextPage;
          _dealerHasMore = res.hasMore;
        });
      }
    } catch (e) {
      if (mounted && reset) setState(() => _dealerError = e.toString());
    } finally {
      if (mounted) {
        setState(() {
          _dealerLoading = false;
          _dealerLoadingMore = false;
        });
      }
    }
  }

  Future<void> _loadCarpenters({required bool reset}) async {
    final business = context.read<AuthBloc>().state.primaryBusiness;
    if (business == null) return;

    if (reset) {
      setState(() {
        _carpLoading = true;
        _carpError = null;
        _carpPage = 0;
      });
    } else {
      if (_carpLoadingMore || !_carpHasMore) return;
      setState(() => _carpLoadingMore = true);
    }

    try {
      final nextPage = reset ? 0 : _carpPage + 1;
      final res = await _businessRepo.getOrderingCarpentersForDistributor(
        business.id,
        page: nextPage,
      );
      if (mounted) {
        setState(() {
          _carpenters = reset ? res.items : [..._carpenters, ...res.items];
          _carpPage = nextPage;
          _carpHasMore = res.hasMore;
        });
      }
    } catch (e) {
      if (mounted && reset) setState(() => _carpError = e.toString());
    } finally {
      if (mounted) {
        setState(() {
          _carpLoading = false;
          _carpLoadingMore = false;
        });
      }
    }
  }

  Future<void> _updateDealerStatus(
    NetworkMemberItem item,
    AccessStatus newStatus,
  ) async {
    final conn = item.dealerConnection;
    final myUserId = context.read<AuthBloc>().state.profile?.id;
    if (conn == null || myUserId == null) return;

    try {
      await _businessRepo.updateDealerConnectionStatus(
        connectionId: conn.id,
        status: newStatus,
        approvedByUserId: myUserId,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${item.business?.businessName ?? 'Dealer'} marked ${newStatus.label}',
            ),
          ),
        );
        _loadDealers(reset: true);
      }
    } on AppFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    }
  }

  Future<void> _openDealerDetailsSheet(NetworkMemberItem item) async {
    final biz = item.business;
    final user = item.profile;
    final conn = item.dealerConnection;
    final dateFmt = DateFormat('dd MMM yyyy');

    String? frontUrl;
    String? backUrl;
    if (biz != null) {
      if (biz.visitingCardFrontPath != null &&
          biz.visitingCardFrontPath!.isNotEmpty) {
        frontUrl = await _authRepo
            .createVisitingCardSignedUrl(biz.visitingCardFrontPath!)
            .catchError((_) => null);
      }
      if (biz.visitingCardBackPath != null &&
          biz.visitingCardBackPath!.isNotEmpty) {
        backUrl = await _authRepo
            .createVisitingCardSignedUrl(biz.visitingCardBackPath!)
            .catchError((_) => null);
      }
    }
    if (!mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  UserAvatar(name: user.fullName, photoUrl: user.photoUrl),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          biz?.displayNameWithShortCode ?? user.fullName,
                          style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                        ),
                        Text(
                          '${user.fullName} • ${user.mobile}',
                          style: Theme.of(ctx).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  if (conn != null) StatusBadge.access(conn.status),
                ],
              ),
              const Divider(height: 24),
              if (biz?.gstNumber != null && biz!.gstNumber!.isNotEmpty)
                _InfoLine(label: 'GST Number', value: biz.gstNumber!),
              if (biz?.formattedAddress != null)
                _InfoLine(
                  label: 'Business Address',
                  value: biz!.formattedAddress!,
                ),
              if (user.birthDate != null)
                _InfoLine(
                  label: 'Birth Date',
                  value: dateFmt.format(user.birthDate!),
                ),
              if (user.anniversaryDate != null)
                _InfoLine(
                  label: 'Anniversary Date',
                  value: dateFmt.format(user.anniversaryDate!),
                ),
              if (biz != null && biz.hasGpsLocation) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () =>
                      launchExternalUrl(ctx, biz.googleMapsUrl!),
                  icon: const Icon(Icons.map_outlined, size: 18),
                  label: const Text('Open Business Location in Maps'),
                ),
              ],
              if (frontUrl != null || backUrl != null) ...[
                const SizedBox(height: 14),
                Text(
                  'Marketing / Visiting ID Card',
                  style: Theme.of(ctx).textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    if (frontUrl != null)
                      Expanded(
                        child: _CardImageTile(label: 'Front', url: frontUrl),
                      ),
                    if (frontUrl != null && backUrl != null)
                      const SizedBox(width: 10),
                    if (backUrl != null)
                      Expanded(
                        child: _CardImageTile(label: 'Back', url: backUrl),
                      ),
                  ],
                ),
              ],
              if (conn != null) ...[
                const SizedBox(height: 18),
                Row(
                  children: [
                    if (conn.status != AccessStatus.blocked)
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            Navigator.pop(ctx);
                            _updateDealerStatus(item, AccessStatus.blocked);
                          },
                          icon: Icon(
                            conn.status == AccessStatus.pending
                                ? Icons.close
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
                          onPressed: () {
                            Navigator.pop(ctx);
                            _updateDealerStatus(item, AccessStatus.active);
                          },
                          icon: const Icon(Icons.check_circle_outline),
                          label: Text(
                            conn.status == AccessStatus.blocked
                                ? 'Unblock'
                                : 'Approve Dealer',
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
    );
  }

  @override
  Widget build(BuildContext context) {
    final business = context.watch<AuthBloc>().state.primaryBusiness;
    final dateFmt = DateFormat('dd MMM yyyy');

    return Scaffold(
      appBar: AppBar(
        leading: const ProfileAvatarButton(),
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Network'),
            SizedBox(width: 8),
            RoleBadgePill(role: UserType.distributor),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: () {
              _loadDealers(reset: true);
              _loadCarpenters(reset: true);
            },
          ),
          if (business != null)
            IconButton(
              tooltip: 'Invite Dealer / Carpenter QR',
              icon: const Icon(Icons.qr_code_2),
              onPressed: () =>
                  _navigator.openInviteCarpenterQr(context, business),
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<_DistNetworkSection>(
                segments: const [
                  ButtonSegment(
                    value: _DistNetworkSection.dealers,
                    label: Text('Dealers'),
                  ),
                  ButtonSegment(
                    value: _DistNetworkSection.carpenters,
                    label: Text('Carpenters'),
                  ),
                ],
                selected: {_section},
                onSelectionChanged: (sel) =>
                    setState(() => _section = sel.first),
              ),
            ),
          ),
          Expanded(
            child: _section == _DistNetworkSection.dealers
                ? _buildDealersList(business)
                : _buildCarpentersList(business, dateFmt),
          ),
        ],
      ),
    );
  }

  Widget _buildDealersList(Business? business) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: TextField(
            controller: _dealerSearchCtrl,
            decoration: InputDecoration(
              hintText: 'Search dealers by name, business, or mobile...',
              prefixIcon: const Icon(Icons.search),
              isDense: true,
              suffixIcon: _dealerQuery.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () {
                        _dealerSearchCtrl.clear();
                        _onDealerSearchChanged('');
                      },
                    )
                  : null,
            ),
            onChanged: _onDealerSearchChanged,
          ),
        ),
        Expanded(
          child: _dealerLoading
              ? const Center(child: CircularProgressIndicator())
              : _dealerError != null
                  ? EmptyStateView(
                      icon: Icons.error_outline,
                      title: 'Could not load dealers',
                      subtitle: _dealerError,
                      action: OutlinedButton(
                        onPressed: () => _loadDealers(reset: true),
                        child: const Text('Retry'),
                      ),
                    )
                  : PaginatedListView<NetworkMemberItem>(
                      items: _dealers,
                      hasMore: _dealerHasMore,
                      isLoadingMore: _dealerLoadingMore,
                      onRefresh: () => _loadDealers(reset: true),
                      onLoadMore: () => _loadDealers(reset: false),
                      emptyWidget: EmptyStateView(
                        icon: Icons.storefront_outlined,
                        title: 'No connected Dealers yet',
                        subtitle:
                            'Share your Distributor invite QR code so Dealers can connect under your business.',
                        action: business != null
                            ? FilledButton.icon(
                                onPressed: () =>
                                    _navigator.openInviteCarpenterQr(
                                  context,
                                  business,
                                ),
                                icon: const Icon(Icons.qr_code_2),
                                label: const Text('Invite Dealer / Carpenter'),
                              )
                            : null,
                      ),
                      itemBuilder: (context, item, _) {
                        final biz = item.business;
                        final user = item.profile;
                        final conn = item.dealerConnection;
                        return Card(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => _openDealerDetailsSheet(item),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      UserAvatar(
                                        name: user.fullName,
                                        photoUrl: user.photoUrl,
                                        radius: 20,
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              biz?.displayNameWithShortCode ??
                                                  user.fullName,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 16,
                                              ),
                                            ),
                                            Text(
                                              '${user.fullName} • ${user.mobile}',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodySmall,
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (conn != null)
                                        StatusBadge.access(conn.status),
                                      if (user.mobile.isNotEmpty) ...[
                                        const SizedBox(width: 6),
                                        IconButton.filledTonal(
                                          tooltip: 'Call ${user.fullName}',
                                          icon: const Icon(Icons.call_outlined),
                                          onPressed: () => launchPhoneCall(
                                            context,
                                            user.mobile,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  if (conn != null &&
                                      conn.status == AccessStatus.pending) ...[
                                    const SizedBox(height: 10),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: OutlinedButton(
                                            onPressed: () =>
                                                _updateDealerStatus(
                                              item,
                                              AccessStatus.blocked,
                                            ),
                                            child: const Text('Reject'),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: FilledButton(
                                            onPressed: () =>
                                                _updateDealerStatus(
                                              item,
                                              AccessStatus.active,
                                            ),
                                            child: const Text('Approve'),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
        ),
      ],
    );
  }

  Widget _buildCarpentersList(Business? business, DateFormat dateFmt) {
    if (_carpLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_carpError != null) {
      return EmptyStateView(
        icon: Icons.error_outline,
        title: 'Could not load carpenters',
        subtitle: _carpError,
        action: OutlinedButton(
          onPressed: () => _loadCarpenters(reset: true),
          child: const Text('Retry'),
        ),
      );
    }
    return PaginatedListView<OrderingCarpenterSummary>(
      items: _carpenters,
      hasMore: _carpHasMore,
      isLoadingMore: _carpLoadingMore,
      onRefresh: () => _loadCarpenters(reset: true),
      onLoadMore: () => _loadCarpenters(reset: false),
      emptyWidget: EmptyStateView(
        icon: Icons.handyman_outlined,
        title: 'No ordering carpenters yet',
        subtitle:
            'Carpenters who place orders directly with your business appear here.',
        action: business != null
            ? FilledButton.icon(
                onPressed: () =>
                    _navigator.openInviteCarpenterQr(context, business),
                icon: const Icon(Icons.qr_code_2),
                label: const Text('Invite Dealer / Carpenter'),
              )
            : null,
      ),
      itemBuilder: (context, c, _) => Card(
        child: ListTile(
          leading: UserAvatar(
            name: c.fullName,
            photoUrl: c.photoUrl,
          ),
          title: Text(
            c.fullName,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            '${c.mobile} • ${c.orderCount} order(s)'
            '${c.lastOrderAt != null ? '\nLast order: ${dateFmt.format(c.lastOrderAt!.toLocal())}' : ''}',
          ),
          isThreeLine: c.lastOrderAt != null,
          trailing: c.mobile.isNotEmpty
              ? IconButton.filledTonal(
                  tooltip: 'Call ${c.fullName}',
                  icon: const Icon(Icons.call_outlined),
                  onPressed: () => launchPhoneCall(context, c.mobile),
                )
              : null,
        ),
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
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

class _CardImageTile extends StatelessWidget {
  const _CardImageTile({required this.label, required this.url});

  final String label;
  final String url;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelSmall),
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
