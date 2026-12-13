import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../app/di/injection.dart';
import '../../../core/errors/failures.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../../../core/widgets/paginated_list_view.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../data/repositories/business_repository.dart';
import '../../../domain/enums/app_enums.dart';
import '../../../domain/models/business.dart';
import '../../../domain/models/user_profile.dart';
import '../../auth/bloc/auth_bloc.dart';
import '../navigation/manufacturer_navigator.dart';

class ManufacturerNetworkTab extends StatefulWidget {
  const ManufacturerNetworkTab({super.key});

  @override
  State<ManufacturerNetworkTab> createState() => _ManufacturerNetworkTabState();
}

class _ManufacturerNetworkTabState extends State<ManufacturerNetworkTab> {
  final _businessRepo = getIt<BusinessRepository>();
  final _navigator = getIt<ManufacturerNavigator>();
  final _searchCtrl = TextEditingController();
  Timer? _debounce;

  List<NetworkMemberItem> _members = const [];
  bool _showDistributors = true;
  bool _showCarpenters = true;
  String _searchQuery = '';
  int _page = 0;
  bool _hasMore = false;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    setState(() => _searchQuery = value);
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (mounted) _load(reset: true);
    });
  }

  Future<void> _load({required bool reset}) async {
    final business = context.read<AuthBloc>().state.primaryBusiness;
    if (business == null) return;

    if (!_showDistributors && !_showCarpenters) {
      setState(() {
        _members = const [];
        _hasMore = false;
        _loading = false;
        _loadingMore = false;
        _error = null;
      });
      return;
    }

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
      final res = await _businessRepo.getNetworkMembersForManufacturer(
        manufacturerBusinessId: business.id,
        includeDistributors: _showDistributors,
        includeCarpenters: _showCarpenters,
        searchQuery: _searchQuery.trim().isEmpty ? null : _searchQuery.trim(),
        page: nextPage,
      );
      if (mounted) {
        setState(() {
          _members = reset ? res.items : [..._members, ...res.items];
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

  Future<void> _updateConnection(
    ManufacturerDistributorConnection conn,
    AccessStatus newStatus,
  ) async {
    final myUserId = context.read<AuthBloc>().state.profile?.id;
    if (myUserId == null) return;
    try {
      await _businessRepo.updateDistributorConnectionStatus(
        connectionId: conn.id,
        status: newStatus,
        approvedByUserId: myUserId,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Distributor status updated to ${newStatus.label}')),
        );
        _load(reset: true);
      }
    } on AppFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  Future<void> _editUser(UserProfile user) async {
    final res = await _navigator.openUserEditor(context, profile: user);
    if (res?.updated == true && mounted) {
      _load(reset: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final business = context.watch<AuthBloc>().state.primaryBusiness;
    final theme = Theme.of(context);
    final isFiltered =
        !_showDistributors || !_showCarpenters || _searchQuery.trim().isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Network'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: () => _load(reset: true),
          ),
          if (business != null)
            IconButton(
              tooltip: 'Invite Distributor QR',
              icon: const Icon(Icons.qr_code_2),
              onPressed: () =>
                  _navigator.openInviteDistributorQr(context, business),
            ),
        ],
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              border: Border(
                bottom: BorderSide(
                  color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
                ),
              ),
            ),
            child: Column(
              children: [
                TextField(
                  controller: _searchCtrl,
                  decoration: InputDecoration(
                    hintText: 'Search name, business, or mobile...',
                    prefixIcon: const Icon(Icons.search),
                    isDense: true,
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            tooltip: 'Clear search',
                            icon: const Icon(Icons.close),
                            onPressed: () {
                              _searchCtrl.clear();
                              _onSearchChanged('');
                            },
                          )
                        : null,
                  ),
                  onChanged: _onSearchChanged,
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () {
                        setState(() => _showDistributors = !_showDistributors);
                        _load(reset: true);
                      },
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Checkbox(
                            value: _showDistributors,
                            visualDensity: VisualDensity.compact,
                            onChanged: (v) {
                              setState(() => _showDistributors = v ?? false);
                              _load(reset: true);
                            },
                          ),
                          const Text('Distributor'),
                          const SizedBox(width: 8),
                        ],
                      ),
                    ),
                    InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () {
                        setState(() => _showCarpenters = !_showCarpenters);
                        _load(reset: true);
                      },
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Checkbox(
                            value: _showCarpenters,
                            visualDensity: VisualDensity.compact,
                            onChanged: (v) {
                              setState(() => _showCarpenters = v ?? false);
                              _load(reset: true);
                            },
                          ),
                          const Text('Carpenter'),
                          const SizedBox(width: 8),
                        ],
                      ),
                    ),
                    const Spacer(),
                    if (!_loading && _error == null)
                      Text(
                        '${_members.length}${_hasMore ? '+' : ''} shown',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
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
                        title: 'Could not load network',
                        subtitle: _error,
                        action: OutlinedButton(
                          onPressed: () => _load(reset: true),
                          child: const Text('Retry'),
                        ),
                      )
                    : PaginatedListView<NetworkMemberItem>(
                        items: _members,
                        hasMore: _hasMore,
                        isLoadingMore: _loadingMore,
                        onRefresh: () => _load(reset: true),
                        onLoadMore: () => _load(reset: false),
                        emptyWidget: EmptyStateView(
                          icon: Icons.groups_outlined,
                          title: isFiltered
                              ? 'No matching members'
                              : 'No network members yet',
                          subtitle: isFiltered
                              ? 'Try adjusting your role checkboxes or search text.'
                              : 'Share your Business QR code to onboard Distributors.',
                          action: (!isFiltered && business != null)
                              ? FilledButton.icon(
                                  onPressed: () =>
                                      _navigator.openInviteDistributorQr(
                                    context,
                                    business,
                                  ),
                                  icon: const Icon(Icons.qr_code_2),
                                  label: const Text('Invite Distributor'),
                                )
                              : null,
                        ),
                        itemBuilder: (context, item, _) => _NetworkMemberCard(
                          item: item,
                          onEdit: () => _editUser(item.profile),
                          onApprove: item.connection != null
                              ? () => _updateConnection(
                                    item.connection!,
                                    AccessStatus.active,
                                  )
                              : null,
                          onBlock: item.connection != null
                              ? () => _updateConnection(
                                    item.connection!,
                                    AccessStatus.blocked,
                                  )
                              : null,
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}

class _NetworkMemberCard extends StatelessWidget {
  const _NetworkMemberCard({
    required this.item,
    required this.onEdit,
    this.onApprove,
    this.onBlock,
  });

  final NetworkMemberItem item;
  final VoidCallback onEdit;
  final VoidCallback? onApprove;
  final VoidCallback? onBlock;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final user = item.profile;
    final business = item.business;
    final conn = item.connection;

    final title = (item.isDistributor && business != null)
        ? business.businessName
        : user.displayName;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  backgroundColor: item.isDistributor
                      ? theme.colorScheme.primaryContainer
                      : theme.colorScheme.secondaryContainer,
                  child: Icon(
                    item.isDistributor
                        ? Icons.storefront_outlined
                        : Icons.handyman_outlined,
                    size: 20,
                    color: item.isDistributor
                        ? theme.colorScheme.onPrimaryContainer
                        : theme.colorScheme.onSecondaryContainer,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 2),
                      if (item.isDistributor && business != null)
                        Text(
                          '${user.displayName} • ${user.mobile}',
                          style: theme.textTheme.bodyMedium,
                        )
                      else
                        Text(
                          user.mobile,
                          style: theme.textTheme.bodyMedium,
                        ),
                      if (user.address != null && user.address!.isNotEmpty)
                        Text(
                          user.address!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Edit User',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: onEdit,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                StatusBadge(
                  label: user.userType.label,
                  color: item.isDistributor ? Colors.teal : Colors.indigo,
                ),
                if (conn != null) StatusBadge.access(conn.status),
              ],
            ),
            if (item.isPendingApproval && onApprove != null && onBlock != null) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: onBlock,
                      child: const Text('Block'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: onApprove,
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
}
