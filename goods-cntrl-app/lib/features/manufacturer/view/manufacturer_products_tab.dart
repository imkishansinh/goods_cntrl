import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../app/di/injection.dart';
import '../../../core/utils/external_launcher.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../../../core/widgets/goods_cntrl_brand.dart';
import '../../../core/widgets/paginated_list_view.dart';
import '../../../core/widgets/profile_avatar_button.dart';
import '../../../data/repositories/product_repository.dart';
import '../../../domain/enums/app_enums.dart';
import '../../../domain/models/product.dart';
import '../../auth/bloc/auth_bloc.dart';
import '../navigation/manufacturer_navigator.dart';

class ManufacturerProductsTab extends StatefulWidget {
  const ManufacturerProductsTab({super.key});

  @override
  State<ManufacturerProductsTab> createState() => _ManufacturerProductsTabState();
}

class _ManufacturerProductsTabState extends State<ManufacturerProductsTab> {
  final _productRepo = getIt<ProductRepository>();
  final _navigator = getIt<ManufacturerNavigator>();

  List<Product> _products = const [];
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
      final res = await _productRepo.getProductsPage(
        manufacturerBusinessId: business.id,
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

  Future<void> _openEditor([Product? product]) async {
    final business = context.read<AuthBloc>().state.primaryBusiness;
    if (business == null) return;
    final res = await _navigator.openProductEditor(
      context,
      manufacturerBusinessId: business.id,
      existingProduct: product,
    );
    if (res?.saved == true && mounted) {
      _load(reset: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: const ProfileAvatarButton(),
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Products'),
            SizedBox(width: 8),
            RoleBadgePill(role: UserType.manufacturer),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openEditor(),
        icon: const Icon(Icons.add),
        label: const Text('Add Product'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? EmptyStateView(
                  icon: Icons.error_outline,
                  title: 'Failed to load products',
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
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
                  onRefresh: () => _load(reset: true),
                  onLoadMore: () => _load(reset: false),
                  emptyWidget: EmptyStateView(
                    icon: Icons.inventory_2_outlined,
                    title: 'No products added yet',
                    subtitle: 'Add your first product like "LaminateXPremium".',
                    action: FilledButton.icon(
                      onPressed: () => _openEditor(),
                      icon: const Icon(Icons.add),
                      label: const Text('Add Product'),
                    ),
                  ),
                  itemBuilder: (context, product, _) {
                    final hasDesc = product.description != null &&
                        product.description!.trim().isNotEmpty;
                    return Card(
                      child: ListTile(
                        title: Text(
                          product.formattedDisplayName,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        subtitle: hasDesc
                            ? Text(
                                product.description!.trim(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                                    ),
                              )
                            : null,
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (product.hasPdfUrl)
                              IconButton(
                                tooltip: 'Open PDF Reference',
                                icon: const Icon(Icons.picture_as_pdf_outlined),
                                onPressed: () =>
                                    launchExternalUrl(context, product.pdfUrl!),
                              ),
                            if (!product.isActive)
                              const Chip(label: Text('Archived')),
                            const Icon(Icons.chevron_right),
                          ],
                        ),
                        onTap: () => _openEditor(product),
                      ),
                    );
                  },
                ),
    );
  }
}
