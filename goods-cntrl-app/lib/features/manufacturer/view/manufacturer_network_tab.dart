import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../app/di/injection.dart';
import '../../../core/utils/external_launcher.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../../../core/widgets/goods_cntrl_brand.dart';
import '../../../core/widgets/paginated_list_view.dart';
import '../../../core/widgets/profile_avatar_button.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../data/repositories/business_repository.dart';
import '../../../domain/enums/app_enums.dart';
import '../../../domain/models/business.dart';
import '../../auth/bloc/auth_bloc.dart';
import '../launcher/manufacturer_config_launcher.dart';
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
  bool _showDealers = true;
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

    if (!_showDistributors && !_showDealers && !_showCarpenters) {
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
        includeDealers: _showDealers,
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

  Future<void> _openMemberDetail(NetworkMemberItem item) async {
    final res = await _navigator.openMemberDetail(context, member: item);
    if (res?.changed == true && mounted) {
      _load(reset: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final business = context.watch<AuthBloc>().state.primaryBusiness;
    final theme = Theme.of(context);
    final isFiltered = !_showDistributors ||
        !_showDealers ||
        !_showCarpenters ||
        _searchQuery.trim().isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        leading: const ProfileAvatarButton(),
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Network'),
            SizedBox(width: 8),
            RoleBadgePill(role: UserType.manufacturer),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Business Configuration',
            icon: const Icon(Icons.tune_outlined),
            onPressed: () =>
                getIt<ManufacturerConfigLauncher>().launch(context),
          ),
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
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () {
                          setState(
                            () => _showDistributors = !_showDistributors,
                          );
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
                            const SizedBox(width: 6),
                          ],
                        ),
                      ),
                      InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () {
                          setState(() => _showDealers = !_showDealers);
                          _load(reset: true);
                        },
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Checkbox(
                              value: _showDealers,
                              visualDensity: VisualDensity.compact,
                              onChanged: (v) {
                                setState(() => _showDealers = v ?? false);
                                _load(reset: true);
                              },
                            ),
                            const Text('Dealer'),
                            const SizedBox(width: 6),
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
                            const SizedBox(width: 10),
                          ],
                        ),
                      ),
                      if (!_loading && _error == null)
                        Text(
                          '${_members.length}${_hasMore ? '+' : ''} shown',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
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
                          onTap: () => _openMemberDetail(item),
                          onCall: () => launchPhoneCall(
                            context,
                            item.profile.mobile,
                          ),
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
    required this.onTap,
    required this.onCall,
  });

  final NetworkMemberItem item;
  final VoidCallback onTap;
  final VoidCallback onCall;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final user = item.profile;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              UserAvatar(
                name: user.fullName,
                photoUrl: user.photoUrl,
                radius: 22,
                backgroundColor: item.isDistributor
                    ? theme.colorScheme.primaryContainer
                    : theme.colorScheme.secondaryContainer,
                foregroundColor: item.isDistributor
                    ? theme.colorScheme.onPrimaryContainer
                    : theme.colorScheme.onSecondaryContainer,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user.fullName,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    if (item.business != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        item.business!.displayNameWithShortCode,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    if (item.parentDistributorName != null &&
                        item.parentDistributorName!.trim().isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        'via ${item.parentDistributorName}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    const SizedBox(height: 2),
                    Text(
                      user.mobile,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        StatusBadge(
                          label: user.userType.label,
                          color: item.isDistributor
                              ? Colors.teal
                              : item.isDealer
                                  ? Colors.deepOrange.shade700
                                  : Colors.indigo,
                        ),
                        if (item.isPendingApproval &&
                            item.effectiveAccessStatus != null)
                          StatusBadge.access(item.effectiveAccessStatus!),
                      ],
                    ),
                  ],
                ),
              ),
              if (user.mobile.isNotEmpty)
                IconButton.filledTonal(
                  tooltip: 'Call ${user.fullName}',
                  icon: const Icon(Icons.call_outlined),
                  onPressed: onCall,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
