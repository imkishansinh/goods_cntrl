import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flow_builder/flow_builder.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/injection.dart';
import '../../../core/errors/failures.dart';
import '../../../core/utils/text_input_rules.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../../../core/widgets/manufacturer_offer_banner_card.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../data/repositories/business_repository.dart';
import '../../../data/repositories/order_repository.dart';
import '../../../data/repositories/product_repository.dart';
import '../../../domain/enums/app_enums.dart';
import '../../../domain/models/business.dart';
import '../../../domain/models/order.dart';
import '../../../domain/models/product.dart';
import '../../../domain/models/user_profile.dart';
import '../../products/view/product_detail_page.dart';
import '../launcher/distributor_order_launcher.dart';

class _DistributorOrderState extends Equatable {
  const _DistributorOrderState({
    this.carpenter,
    this.manufacturer,
    this.createdOrderId,
  });

  final UserProfile? carpenter;
  final Business? manufacturer;
  final String? createdOrderId;

  _DistributorOrderState copyWith({
    UserProfile? carpenter,
    Business? manufacturer,
    String? createdOrderId,
  }) {
    return _DistributorOrderState(
      carpenter: carpenter ?? this.carpenter,
      manufacturer: manufacturer ?? this.manufacturer,
      createdOrderId: createdOrderId ?? this.createdOrderId,
    );
  }

  @override
  List<Object?> get props => [carpenter, manufacturer, createdOrderId];
}

class DistributorOrderFlowPage extends StatelessWidget {
  const DistributorOrderFlowPage({super.key, required this.args});

  final DistributorOrderArgs args;

  @override
  Widget build(BuildContext context) {
    return FlowBuilder<_DistributorOrderState>(
      state: const _DistributorOrderState(),
      onComplete: (state) {
        context.pop(
          DistributorOrderResult(
            created: state.createdOrderId != null,
            orderId: state.createdOrderId,
          ),
        );
      },
      onGeneratePages: (state, pages) {
        final needsCarpenter = args.orderType == OrderType.carpenter;
        final canProceedToProducts = state.manufacturer != null &&
            (!needsCarpenter || state.carpenter != null);
        return [
          MaterialPage(
            child: _SelectCarpenterAndMfgStep(
              distributorBusinessId: args.distributorBusinessId,
              orderType: args.orderType,
              initialProduct: args.initialProduct,
            ),
          ),
          if (canProceedToProducts)
            MaterialPage(
              child: _SelectProductsStep(
                distributorBusinessId: args.distributorBusinessId,
                orderType: args.orderType,
                carpenter: state.carpenter,
                manufacturer: state.manufacturer!,
                initialProduct: args.initialProduct,
              ),
            ),
        ];
      },
    );
  }
}

class _SelectCarpenterAndMfgStep extends StatefulWidget {
  const _SelectCarpenterAndMfgStep({
    required this.distributorBusinessId,
    required this.orderType,
    this.initialProduct,
  });

  final String distributorBusinessId;
  final OrderType orderType;
  final Product? initialProduct;

  @override
  State<_SelectCarpenterAndMfgStep> createState() =>
      _SelectCarpenterAndMfgStepState();
}

class _SelectCarpenterAndMfgStepState extends State<_SelectCarpenterAndMfgStep> {
  final _businessRepo = getIt<BusinessRepository>();
  final _carpenterSearchCtrl = TextEditingController();
  Timer? _searchDebounce;

  List<UserProfile> _carpenterSuggestions = const [];
  List<Business> _manufacturers = const [];
  UserProfile? _selectedCarpenter;
  Business? _selectedManufacturer;
  bool _loading = true;
  bool _searchingCarpenters = false;
  bool _hasAnyInvitedCarpenters = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _carpenterSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final isCarpenterOrder = widget.orderType == OrderType.carpenter;
      final conns = await _businessRepo.getManufacturerConnectionsForDistributor(
        widget.distributorBusinessId,
      );
      final carpenters = isCarpenterOrder
          ? await _businessRepo.searchInvitedCarpentersForDistributor(
              distributorBusinessId: widget.distributorBusinessId,
              limit: 20,
            )
          : const <UserProfile>[];
      final activeMfgs = conns
          .where((c) => c.status == AccessStatus.active && c.manufacturerBusiness != null)
          .map((c) => c.manufacturerBusiness!)
          .toList();

      if (mounted) {
        setState(() {
          _carpenterSuggestions = carpenters;
          _hasAnyInvitedCarpenters = !isCarpenterOrder || carpenters.isNotEmpty;
          _manufacturers = activeMfgs;
          final initialMfgId = widget.initialProduct?.manufacturerBusinessId;
          if (initialMfgId != null) {
            final matching = activeMfgs.where((m) => m.id == initialMfgId);
            if (matching.isNotEmpty) {
              _selectedManufacturer = matching.first;
            }
          }
          if (_selectedManufacturer == null && activeMfgs.length == 1) {
            _selectedManufacturer = activeMfgs.first;
          }
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _onCarpenterSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 300), () {
      if (mounted) _searchCarpenters(value);
    });
  }

  Future<void> _searchCarpenters(String query) async {
    setState(() => _searchingCarpenters = true);
    try {
      final results = await _businessRepo.searchInvitedCarpentersForDistributor(
        distributorBusinessId: widget.distributorBusinessId,
        searchQuery: query.trim().isEmpty ? null : query.trim(),
        limit: 20,
      );
      if (mounted) {
        setState(() => _carpenterSuggestions = results);
      }
    } catch (_) {
      // Keep previous list on transient search error
    } finally {
      if (mounted) setState(() => _searchingCarpenters = false);
    }
  }

  void _selectCarpenter(UserProfile carpenter) {
    FocusScope.of(context).unfocus();
    setState(() {
      _selectedCarpenter = carpenter;
    });
  }

  void _clearSelectedCarpenter() {
    setState(() {
      _selectedCarpenter = null;
      _carpenterSearchCtrl.clear();
    });
    _searchCarpenters('');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isCarpenterOrder = widget.orderType == OrderType.carpenter;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          isCarpenterOrder
              ? 'Order on Behalf of Carpenter'
              : 'Order from Manufacturer',
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? EmptyStateView(
                  icon: Icons.error_outline,
                  title: 'Failed to load data',
                  subtitle: _error,
                  action: OutlinedButton(onPressed: _load, child: const Text('Retry')),
                )
              : isCarpenterOrder && !_hasAnyInvitedCarpenters
                  ? const EmptyStateView(
                      icon: Icons.person_add_alt_1_outlined,
                      title: 'No invited Carpenters yet',
                      subtitle:
                          'Share your Distributor invite QR code to onboard Carpenters first.',
                    )
                  : ListView(
                      padding: const EdgeInsets.all(20),
                      children: [
                        if (isCarpenterOrder) ...[
                          if (_selectedCarpenter != null) ...[
                          Text(
                            'Selected Carpenter *',
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Card(
                            color: theme.colorScheme.secondaryContainer
                                .withValues(alpha: 0.45),
                            child: ListTile(
                              leading: UserAvatar(
                                name: _selectedCarpenter!.fullName,
                                photoUrl: _selectedCarpenter!.photoUrl,
                              ),
                              title: Text(
                                _selectedCarpenter!.displayName,
                                style: const TextStyle(fontWeight: FontWeight.w600),
                              ),
                              subtitle: Text(_selectedCarpenter!.mobile),
                              trailing: TextButton(
                                onPressed: _clearSelectedCarpenter,
                                child: const Text('Change'),
                              ),
                            ),
                          ),
                        ] else ...[
                          TextField(
                            controller: _carpenterSearchCtrl,
                            decoration: InputDecoration(
                              labelText: 'Search Carpenter *',
                              hintText: 'Type name or mobile number...',
                              prefixIcon: const Icon(Icons.search),
                              suffixIcon: _searchingCarpenters
                                  ? const Padding(
                                      padding: EdgeInsets.all(12),
                                      child: SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      ),
                                    )
                                  : _carpenterSearchCtrl.text.isNotEmpty
                                      ? IconButton(
                                          tooltip: 'Clear',
                                          icon: const Icon(Icons.close),
                                          onPressed: () {
                                            _carpenterSearchCtrl.clear();
                                            _searchCarpenters('');
                                          },
                                        )
                                      : null,
                            ),
                            onChanged: (v) {
                              setState(() {});
                              _onCarpenterSearchChanged(v);
                            },
                          ),
                          const SizedBox(height: 8),
                          Container(
                            constraints: const BoxConstraints(maxHeight: 240),
                            decoration: BoxDecoration(
                              border: Border.all(
                                color: theme.colorScheme.outlineVariant,
                              ),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: _carpenterSuggestions.isEmpty
                                ? Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: Text(
                                      'No carpenters match "${_carpenterSearchCtrl.text.trim()}"',
                                      style: theme.textTheme.bodyMedium?.copyWith(
                                        color: theme.colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  )
                                : ListView.separated(
                                    shrinkWrap: true,
                                    itemCount: _carpenterSuggestions.length,
                                    separatorBuilder: (_, _) =>
                                        const Divider(height: 1),
                                    itemBuilder: (context, index) {
                                      final c = _carpenterSuggestions[index];
                                      return ListTile(
                                        dense: true,
                                        leading: UserAvatar(
                                          name: c.fullName,
                                          photoUrl: c.photoUrl,
                                          radius: 18,
                                        ),
                                        title: Text(
                                          c.displayName,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        subtitle: Text(c.mobile),
                                        onTap: () => _selectCarpenter(c),
                                      );
                                    },
                                  ),
                          ),
                        ],
                        ],
                        if (!isCarpenterOrder) ...[
                          Text(
                            'Place a Distributor Order Request directly with your Manufacturer. The Manufacturer will review and process this order.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],
                        if (isCarpenterOrder) const SizedBox(height: 16),
                        DropdownButtonFormField<Business>(
                          initialValue: _selectedManufacturer,
                          decoration: const InputDecoration(
                            labelText: 'Select Manufacturer *',
                          ),
                          items: _manufacturers
                              .map(
                                (m) => DropdownMenuItem(
                                  value: m,
                                  child: Text(m.businessName),
                                ),
                              )
                              .toList(),
                          onChanged: (v) => setState(() => _selectedManufacturer = v),
                        ),
                        const SizedBox(height: 24),
                        FilledButton(
                          onPressed: (_selectedManufacturer != null &&
                                  (!isCarpenterOrder || _selectedCarpenter != null))
                              ? () => context.flow<_DistributorOrderState>().update(
                                    (s) => s.copyWith(
                                      carpenter: _selectedCarpenter,
                                      manufacturer: _selectedManufacturer,
                                    ),
                                  )
                              : null,
                          child: const Text('Next: Select Products'),
                        ),
                      ],
                    ),
    );
  }
}

class _SelectProductsStep extends StatefulWidget {
  const _SelectProductsStep({
    required this.distributorBusinessId,
    required this.orderType,
    required this.manufacturer,
    this.carpenter,
    this.initialProduct,
  });

  final String distributorBusinessId;
  final OrderType orderType;
  final UserProfile? carpenter;
  final Business manufacturer;
  final Product? initialProduct;

  @override
  State<_SelectProductsStep> createState() => _SelectProductsStepState();
}

class _SelectProductsStepState extends State<_SelectProductsStep> {
  final _productRepo = getIt<ProductRepository>();
  final _businessRepo = getIt<BusinessRepository>();
  final _orderRepo = getIt<OrderRepository>();
  final _notesCtrl = TextEditingController();

  List<Product> _products = const [];
  List<ManufacturerOrderOffer> _offers = const [];
  final Map<String, OrderItemDraft> _cart = {};
  bool _loading = true;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialProduct;
    if (initial != null &&
        initial.manufacturerBusinessId == widget.manufacturer.id) {
      _cart[initial.id] = OrderItemDraft(
        productId: initial.id,
        productName: initial.formattedDisplayName,
        quantity: 1,
      );
    }
    _loadProducts();
  }

  @override
  void dispose() {
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadProducts() async {
    try {
      final results = await Future.wait([
        _productRepo.getProducts(
          manufacturerBusinessId: widget.manufacturer.id,
          activeOnly: true,
        ),
        if (widget.orderType == OrderType.distributor)
          _businessRepo
              .getVisibleManufacturerOrderOffers(
                manufacturerIds: [widget.manufacturer.id],
              )
              .catchError((_) => const <ManufacturerOrderOffer>[])
        else
          Future.value(const <ManufacturerOrderOffer>[]),
      ]);
      if (mounted) {
        setState(() {
          _products = results[0] as List<Product>;
          _offers = results[1] as List<ManufacturerOrderOffer>;
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _updateQty(Product product, double delta) {
    setState(() {
      final existing = _cart[product.id];
      final nextQty = (existing?.quantity ?? 0) + delta;
      if (nextQty <= 0) {
        _cart.remove(product.id);
      } else {
        _cart[product.id] = OrderItemDraft(
          productId: product.id,
          productName: product.formattedDisplayName,
          quantity: nextQty,
        );
      }
    });
  }

  Future<void> _submit() async {
    if (_cart.isEmpty) return;
    setState(() => _submitting = true);
    try {
      final orderId = widget.orderType == OrderType.distributor
          ? await _orderRepo.createDistributorOrder(
              manufacturerBusinessId: widget.manufacturer.id,
              distributorBusinessId: widget.distributorBusinessId,
              items: _cart.values.toList(),
              notes: _notesCtrl.text,
            )
          : await _orderRepo.createOrder(
              manufacturerBusinessId: widget.manufacturer.id,
              distributorBusinessId: widget.distributorBusinessId,
              carpenterUserId: widget.carpenter!.id,
              items: _cart.values.toList(),
              notes: _notesCtrl.text,
            );
      if (mounted) {
        context.flow<_DistributorOrderState>().complete(
              (s) => s.copyWith(createdOrderId: orderId),
            );
      }
    } on AppFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeOffers = _offers.where((o) => o.hasActiveOffers).toList();
    return Scaffold(
      appBar: AppBar(
        title: Text('Products — ${widget.manufacturer.businessName}'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                if (activeOffers.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: ManufacturerOfferBannerCard(
                      offers: activeOffers,
                      compact: true,
                    ),
                  ),
                Expanded(
                  child: _products.isEmpty
                      ? const EmptyStateView(
                          icon: Icons.inventory_2_outlined,
                          title: 'No active products found',
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(16),
                          itemCount: _products.length + 1,
                          separatorBuilder: (_, _) => const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            if (index == _products.length) {
                              return TextField(
                                controller: _notesCtrl,
                                maxLines: 2,
                                inputFormatters: [
                                  TextInputRules.addressOrNotesFormatter,
                                ],
                                decoration: const InputDecoration(
                                  labelText: 'Order Notes (Optional)',
                                ),
                              );
                            }
                            final product = _products[index];
                            final qty = _cart[product.id]?.quantity ?? 0;
                            return Card(
                              child: ListTile(
                                onTap: () => context.push(
                                  ProductDetailPage.routePath,
                                  extra: ProductDetailArgs(product: product),
                                ),
                                title: Text(
                                  product.formattedDisplayName,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodyMedium
                                      ?.copyWith(fontWeight: FontWeight.w600),
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      icon: const Icon(Icons.remove_circle_outline),
                                      onPressed:
                                          qty > 0 ? () => _updateQty(product, -1) : null,
                                    ),
                                    Text(
                                      qty.toStringAsFixed(0),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 15,
                                      ),
                                    ),
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      icon: const Icon(Icons.add_circle_outline),
                                      onPressed: () => _updateQty(product, 1),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
                SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: FilledButton(
                      onPressed: (_cart.isEmpty || _submitting) ? null : _submit,
                      child: _submitting
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text('Submit Order (${_cart.length} items)'),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
