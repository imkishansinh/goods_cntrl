import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/injection.dart';
import '../../../core/utils/external_launcher.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../../../core/widgets/goods_cntrl_brand.dart';
import '../../../core/widgets/paginated_list_view.dart';
import '../../../core/widgets/profile_avatar_button.dart';
import '../../../data/repositories/business_repository.dart';
import '../../../data/repositories/product_repository.dart';
import '../../../domain/enums/app_enums.dart';
import '../../../domain/models/product.dart';
import '../../auth/bloc/auth_bloc.dart';
import '../../kyc/view/widgets/kyc_nudge_banner.dart';
import '../../notifications/view/notification_bell_button.dart';
import '../../products/view/product_detail_page.dart';
import '../navigation/distributor_navigator.dart';

class DistributorProductsTab extends StatefulWidget {
  const DistributorProductsTab({super.key});

  @override
  State<DistributorProductsTab> createState() => _DistributorProductsTabState();
}

class _DistributorProductsTabState extends State<DistributorProductsTab> {
  final _productRepo = getIt<ProductRepository>();
  final _businessRepo = getIt<BusinessRepository>();
  final _navigator = getIt<DistributorNavigator>();
  final _searchCtrl = TextEditingController();
  Timer? _debounce;

  List<Product> _products = const [];
  int _connectedManufacturerCount = 0;
  String _query = '';
  int _page = 0;
  bool _hasMore = false;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadConnectedManufacturerCount();
    _load(reset: true);
  }

  Future<void> _loadConnectedManufacturerCount() async {
    final business = context.read<AuthBloc>().state.primaryBusiness;
    if (business == null) return;
    try {
      final count = await _businessRepo
          .getActiveManufacturerCountForDistributor(business.id);
      if (mounted && count != _connectedManufacturerCount) {
        setState(() => _connectedManufacturerCount = count);
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    setState(() => _query = value);
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (mounted) _load(reset: true);
    });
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
      final res = await _productRepo.getProductsPage(
        activeOnly: true,
        searchQuery: _query.trim().isEmpty ? null : _query.trim(),
        page: nextPage,
      );
      if (mounted) {
        setState(() {
          _products = reset ? res.items : [..._products, ...res.items];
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

  Future<void> _openProductDetail(Product product) async {
    final shouldOrder = await context.push<bool>(
      ProductDetailPage.routePath,
      extra: ProductDetailArgs(
        product: product,
        showOrderAction: true,
      ),
    );
    if (shouldOrder == true && mounted) {
      await _startOrder(product);
    }
  }

  Future<void> _startOrder([Product? initialProduct]) async {
    final orderType = await showModalBottomSheet<OrderType>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.factory_outlined),
              title: const Text('Order from Manufacturer'),
              subtitle: const Text('Place a stock order for your business'),
              onTap: () => Navigator.of(ctx).pop(OrderType.distributor),
            ),
            ListTile(
              leading: const Icon(Icons.handyman_outlined),
              title: const Text('Order for Carpenter'),
              subtitle: const Text('Create an order on behalf of a carpenter'),
              onTap: () => Navigator.of(ctx).pop(OrderType.carpenter),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (orderType == null || !mounted) return;

    final isDistOrder = orderType == OrderType.distributor;
    final allowed = await ensureKycVerifiedOrPrompt(
      context,
      actionDescription: isDistOrder
          ? 'place orders to Manufacturers'
          : 'place orders for Carpenters',
    );
    if (!allowed || !mounted) return;

    final business = context.read<AuthBloc>().state.primaryBusiness;
    if (business == null) return;

    final res = isDistOrder
        ? await _navigator.openCreateDistributorOrder(
            context,
            distributorBusinessId: business.id,
            initialProduct: initialProduct,
          )
        : await _navigator.openCreateOrderForCarpenter(
            context,
            distributorBusinessId: business.id,
            initialProduct: initialProduct,
          );
    if (res?.created == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Order placed!')),
      );
      _navigator.openOrdersTab(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final showManufacturerName = _connectedManufacturerCount > 1 ||
        _products.map((p) => p.manufacturerBusinessId).toSet().length > 1;
    return Scaffold(
      appBar: AppBar(
        leading: const ProfileAvatarButton(),
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Products'),
            SizedBox(width: 8),
            RoleBadgePill(role: UserType.distributor),
          ],
        ),
        actions: const [NotificationBellButton()],
      ),
      body: Column(
        children: [
          const KycNudgeBanner(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              controller: _searchCtrl,
              decoration: InputDecoration(
                hintText:
                    'Search by product name, product code, or finishing code...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _query.isNotEmpty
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
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? EmptyStateView(
                        icon: Icons.error_outline,
                        title: 'Could not load products',
                        subtitle: _error,
                        action: OutlinedButton(
                          onPressed: () => _load(reset: true),
                          child: const Text('Retry'),
                        ),
                      )
                    : PaginatedListView<Product>(
                        items: _products,
                        hasMore: _hasMore,
                        isLoadingMore: _loadingMore,
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                        onRefresh: () => _load(reset: true),
                        onLoadMore: () => _load(reset: false),
                        emptyWidget: const EmptyStateView(
                          icon: Icons.inventory_2_outlined,
                          title: 'No products found',
                          subtitle:
                              'Products from your connected Manufacturers appear here.',
                        ),
                        itemBuilder: (context, product, _) {
                          final subtitleParts = [
                            if (showManufacturerName &&
                                product.manufacturerName != null &&
                                product.manufacturerName!.trim().isNotEmpty)
                              product.manufacturerName!.trim(),
                            if (product.description != null &&
                                product.description!.trim().isNotEmpty)
                              product.description!.trim(),
                          ];
                          return Card(
                            child: ListTile(
                              onTap: () => _openProductDetail(product),
                              title: Text(
                                product.formattedDisplayName,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: subtitleParts.isEmpty
                                  ? null
                                  : Text(
                                      subtitleParts.join(' • '),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.bodySmall?.copyWith(
                                        color: theme.colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (product.hasPdfUrl)
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      tooltip: 'Open PDF Reference',
                                      icon: const Icon(
                                        Icons.picture_as_pdf_outlined,
                                        size: 20,
                                      ),
                                      onPressed: () => launchExternalUrl(
                                        context,
                                        product.pdfUrl!,
                                      ),
                                    ),
                                  FilledButton.tonal(
                                    style: FilledButton.styleFrom(
                                      minimumSize: const Size(56, 36),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                      ),
                                    ),
                                    onPressed: () => _startOrder(product),
                                    child: const Text('Order'),
                                  ),
                                ],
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
