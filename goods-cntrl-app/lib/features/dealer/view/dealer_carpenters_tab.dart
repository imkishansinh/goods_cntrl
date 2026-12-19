import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

import '../../../app/di/injection.dart';
import '../../../core/utils/external_launcher.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../../../core/widgets/goods_cntrl_brand.dart';
import '../../../core/widgets/paginated_list_view.dart';
import '../../../core/widgets/profile_avatar_button.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../data/repositories/business_repository.dart';
import '../../../domain/enums/app_enums.dart';
import '../../../domain/models/business.dart';
import '../../auth/bloc/auth_bloc.dart';
import '../navigation/dealer_navigator.dart';

class DealerCarpentersTab extends StatefulWidget {
  const DealerCarpentersTab({super.key});

  @override
  State<DealerCarpentersTab> createState() => _DealerCarpentersTabState();
}

class _DealerCarpentersTabState extends State<DealerCarpentersTab> {
  final _businessRepo = getIt<BusinessRepository>();
  final _navigator = getIt<DealerNavigator>();

  List<OrderingCarpenterSummary> _carpenters = const [];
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

  Future<void> _load({required bool reset}) async {
    final business = context.read<AuthBloc>().state.primaryBusiness;
    if (business == null) return;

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
      final res = await _businessRepo.getOrderingCarpentersForDealer(
        business.id,
        page: nextPage,
      );
      if (mounted) {
        setState(() {
          _carpenters = reset ? res.items : [..._carpenters, ...res.items];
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
            Text('Carpenters'),
            SizedBox(width: 8),
            RoleBadgePill(role: UserType.dealer),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: () => _load(reset: true),
          ),
          if (business != null)
            IconButton(
              tooltip: 'Invite Carpenter QR',
              icon: const Icon(Icons.qr_code_2),
              onPressed: () =>
                  _navigator.openInviteCarpenterQr(context, business),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? EmptyStateView(
                  icon: Icons.error_outline,
                  title: 'Could not load carpenters',
                  subtitle: _error,
                  action: OutlinedButton(
                    onPressed: () => _load(reset: true),
                    child: const Text('Retry'),
                  ),
                )
              : PaginatedListView<OrderingCarpenterSummary>(
                  items: _carpenters,
                  hasMore: _hasMore,
                  isLoadingMore: _loadingMore,
                  onRefresh: () => _load(reset: true),
                  onLoadMore: () => _load(reset: false),
                  emptyWidget: EmptyStateView(
                    icon: Icons.handyman_outlined,
                    title: 'No ordering carpenters yet',
                    subtitle:
                        'Carpenters who place orders with your dealership will appear here.',
                    action: business != null
                        ? FilledButton.icon(
                            onPressed: () => _navigator.openInviteCarpenterQr(
                              context,
                              business,
                            ),
                            icon: const Icon(Icons.qr_code_2),
                            label: const Text('Invite Carpenter'),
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
                              onPressed: () =>
                                  launchPhoneCall(context, c.mobile),
                            )
                          : null,
                    ),
                  ),
                ),
    );
  }
}
