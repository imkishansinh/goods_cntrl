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
import '../launcher/dealer_order_launcher.dart';

class _DealerOrderState extends Equatable {
  const _DealerOrderState({
    this.carpenter,
    this.distributor,
    this.manufacturer,
    this.createdOrderId,
  });

  final UserProfile? carpenter;
  final Business? distributor;
  final Business? manufacturer;
  final String? createdOrderId;

  _DealerOrderState copyWith({
    UserProfile? carpenter,
    Business? distributor,
    Business? manufacturer,
    String? createdOrderId,
  }) {
    return _DealerOrderState(
      carpenter: carpenter ?? this.carpenter,
      distributor: distributor ?? this.distributor,
      manufacturer: manufacturer ?? this.manufacturer,
      createdOrderId: createdOrderId ?? this.createdOrderId,
    );
  }

  @override
  List<Object?> get props => [
        carpenter,
        distributor,
        manufacturer,
        createdOrderId,
      ];
}

class DealerOrderFlowPage extends StatelessWidget {
  const DealerOrderFlowPage({super.key, required this.args});

  final DealerOrderArgs args;

  @override
  Widget build(BuildContext context) {
    return FlowBuilder<_DealerOrderState>(
      state: const _DealerOrderState(),
      onComplete: (state) {
        context.pop(
          DealerOrderResult(
            created: state.createdOrderId != null,
            orderId: state.createdOrderId,
          ),
        );
      },
      onGeneratePages: (state, pages) {
        final needsCarpenter = args.orderType == OrderType.carpenter;
        final canProceed = state.distributor != null &&
            state.manufacturer != null &&
            (!needsCarpenter || state.carpenter != null);
        return [
          MaterialPage(
            child: _SelectPartnerAndMfgStep(
              dealerBusinessId: args.dealerBusinessId,
              orderType: args.orderType,
              initialProduct: args.initialProduct,
            ),
          ),
          if (canProceed)
            MaterialPage(
              child: _SelectDealerProductsStep(
                dealerBusinessId: args.dealerBusinessId,
                orderType: args.orderType,
                carpenter: state.carpenter,
                distributor: state.distributor!,
                manufacturer: state.manufacturer!,
                initialProduct: args.initialProduct,
              ),
            ),
        ];
      },
    );
  }
}

class _SelectPartnerAndMfgStep extends StatefulWidget {
  const _SelectPartnerAndMfgStep({
    required this.dealerBusinessId,
    required this.orderType,
    this.initialProduct,
  });

  final String dealerBusinessId;
  final OrderType orderType;
  final Product? initialProduct;

  @override
  State<_SelectPartnerAndMfgStep> createState() =>
      _SelectPartnerAndMfgStepState();
}

class _SelectPartnerAndMfgStepState extends State<_SelectPartnerAndMfgStep> {
  final _businessRepo = getIt<BusinessRepository>();
  final _carpenterSearchCtrl = TextEditingController();
  Timer? _searchDebounce;

  List<UserProfile> _carpenterSuggestions = const [];
  List<Business> _distributors = const [];
  Map<String, List<Business>> _mfgsByDistributor = const {};

  UserProfile? _selectedCarpenter;
  Business? _selectedDistributor;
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
      final distConns = await _businessRepo.getDistributorConnectionsForDealer(
        widget.dealerBusinessId,
      );
      final activeDists = distConns
          .where(
            (c) =>
                c.status == AccessStatus.active &&
                c.distributorBusiness != null,
          )
          .map((c) => c.distributorBusiness!)
          .toList();

      final mfgsMap = <String, List<Business>>{};
      for (final dist in activeDists) {
        final mfgConns =
            await _businessRepo.getManufacturerConnectionsForDistributor(
          dist.id,
        );
        mfgsMap[dist.id] = mfgConns
            .where(
              (c) =>
                  c.status == AccessStatus.active &&
                  c.manufacturerBusiness != null,
            )
            .map((c) => c.manufacturerBusiness!)
            .toList();
      }

      final carpenters = isCarpenterOrder
          ? await _businessRepo.searchInvitedCarpentersForDealer(
              dealerBusinessId: widget.dealerBusinessId,
              limit: 20,
            )
          : const <UserProfile>[];

      if (mounted) {
        setState(() {
          _distributors = activeDists;
          _mfgsByDistributor = mfgsMap;
          _carpenterSuggestions = carpenters;
          _hasAnyInvitedCarpenters = !isCarpenterOrder || carpenters.isNotEmpty;

          final initialMfgId = widget.initialProduct?.manufacturerBusinessId;
          if (initialMfgId != null) {
            for (final dist in activeDists) {
              final matching = (mfgsMap[dist.id] ?? const [])
                  .where((m) => m.id == initialMfgId);
              if (matching.isNotEmpty) {
                _selectedDistributor = dist;
                _selectedManufacturer = matching.first;
                break;
              }
            }
          }

          _selectedDistributor ??=
              activeDists.isNotEmpty ? activeDists.first : null;
          if (_selectedDistributor != null && _selectedManufacturer == null) {
            final mfgs = mfgsMap[_selectedDistributor!.id] ?? const [];
            if (mfgs.length == 1) {
              _selectedManufacturer = mfgs.first;
            }
          }
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _onDistributorChanged(Business? next) {
    setState(() {
      _selectedDistributor = next;
      final mfgs =
          next != null ? (_mfgsByDistributor[next.id] ?? const []) : const [];
      if (_selectedManufacturer != null &&
          !mfgs.any((m) => m.id == _selectedManufacturer!.id)) {
        _selectedManufacturer = mfgs.length == 1 ? mfgs.first : null;
      }
    });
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
      final results = await _businessRepo.searchInvitedCarpentersForDealer(
        dealerBusinessId: widget.dealerBusinessId,
        searchQuery: query.trim().isEmpty ? null : query.trim(),
        limit: 20,
      );
      if (mounted) {
        setState(() => _carpenterSuggestions = results);
      }
    } catch (_) {
      // Keep previous list
    } finally {
      if (mounted) setState(() => _searchingCarpenters = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isCarpenterOrder = widget.orderType == OrderType.carpenter;
    final availableMfgs = _selectedDistributor != null
        ? (_mfgsByDistributor[_selectedDistributor!.id] ?? const <Business>[])
        : const <Business>[];

    return Scaffold(
      appBar: AppBar(
        title: Text(
          isCarpenterOrder
              ? 'Order on Behalf of Carpenter'
              : 'Order from Distributor',
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? EmptyStateView(
                  icon: Icons.error_outline,
                  title: 'Failed to load data',
                  subtitle: _error,
                  action: OutlinedButton(
                    onPressed: _load,
                    child: const Text('Retry'),
                  ),
                )
              : _distributors.isEmpty
                  ? const EmptyStateView(
                      icon: Icons.storefront_outlined,
                      title: 'No active Distributor connection',
                      subtitle:
                          'Connect to a Distributor in Profile and wait for approval.',
                    )
                  : isCarpenterOrder && !_hasAnyInvitedCarpenters
                      ? const EmptyStateView(
                          icon: Icons.person_add_alt_1_outlined,
                          title: 'No invited Carpenters yet',
                          subtitle:
                              'Share your Dealer invite QR code to onboard Carpenters first.',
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
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    subtitle: Text(_selectedCarpenter!.mobile),
                                    trailing: TextButton(
                                      onPressed: () {
                                        setState(() {
                                          _selectedCarpenter = null;
                                          _carpenterSearchCtrl.clear();
                                        });
                                        _searchCarpenters('');
                                      },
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
                                  constraints:
                                      const BoxConstraints(maxHeight: 220),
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
                                            style: theme.textTheme.bodyMedium
                                                ?.copyWith(
                                              color: theme
                                                  .colorScheme.onSurfaceVariant,
                                            ),
                                          ),
                                        )
                                      : ListView.separated(
                                          shrinkWrap: true,
                                          itemCount:
                                              _carpenterSuggestions.length,
                                          separatorBuilder: (_, _) =>
                                              const Divider(height: 1),
                                          itemBuilder: (context, index) {
                                            final c =
                                                _carpenterSuggestions[index];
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
                                              onTap: () {
                                                FocusScope.of(context)
                                                    .unfocus();
                                                setState(
                                                  () => _selectedCarpenter = c,
                                                );
                                              },
                                            );
                                          },
                                        ),
                                ),
                              ],
                              const SizedBox(height: 16),
                            ] else ...[
                              Text(
                                'Place a Dealer Stock Order directly with your connected Distributor. Your Distributor will review and fulfill this order.',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 16),
                            ],
                            DropdownButtonFormField<Business>(
                              initialValue: _selectedDistributor,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Select Distributor *',
                              ),
                              items: _distributors
                                  .map(
                                    (d) => DropdownMenuItem(
                                      value: d,
                                      child: Text(
                                        d.displayNameWithShortCode,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: _onDistributorChanged,
                            ),
                            const SizedBox(height: 16),
                            DropdownButtonFormField<Business>(
                              initialValue: _selectedManufacturer,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Select Manufacturer *',
                              ),
                              items: availableMfgs
                                  .map(
                                    (m) => DropdownMenuItem(
                                      value: m,
                                      child: Text(
                                        m.displayNameWithShortCode,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (v) =>
                                  setState(() => _selectedManufacturer = v),
                            ),
                            const SizedBox(height: 24),
                            FilledButton(
                              onPressed: (_selectedDistributor != null &&
                                      _selectedManufacturer != null &&
                                      (!isCarpenterOrder ||
                                          _selectedCarpenter != null))
                                  ? () => context
                                      .flow<_DealerOrderState>()
                                      .update(
                                        (s) => s.copyWith(
                                          carpenter: _selectedCarpenter,
                                          distributor: _selectedDistributor,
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

class _SelectDealerProductsStep extends StatefulWidget {
  const _SelectDealerProductsStep({
    required this.dealerBusinessId,
    required this.orderType,
    required this.distributor,
    required this.manufacturer,
    this.carpenter,
    this.initialProduct,
  });

  final String dealerBusinessId;
  final OrderType orderType;
  final UserProfile? carpenter;
  final Business distributor;
  final Business manufacturer;
  final Product? initialProduct;

  @override
  State<_SelectDealerProductsStep> createState() =>
      _SelectDealerProductsStepState();
}

class _SelectDealerProductsStepState extends State<_SelectDealerProductsStep> {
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
    _loadData();
  }

  @override
  void dispose() {
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    try {
      final results = await Future.wait([
        _productRepo.getProducts(
          manufacturerBusinessId: widget.manufacturer.id,
          activeOnly: true,
        ),
        if (widget.orderType == OrderType.dealer)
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
      final orderId = widget.orderType == OrderType.dealer
          ? await _orderRepo.createDealerOrder(
              manufacturerBusinessId: widget.manufacturer.id,
              distributorBusinessId: widget.distributor.id,
              dealerBusinessId: widget.dealerBusinessId,
              items: _cart.values.toList(),
              notes: _notesCtrl.text,
            )
          : await _orderRepo.createOrder(
              manufacturerBusinessId: widget.manufacturer.id,
              distributorBusinessId: widget.distributor.id,
              dealerBusinessId: widget.dealerBusinessId,
              carpenterUserId: widget.carpenter!.id,
              items: _cart.values.toList(),
              notes: _notesCtrl.text,
            );
      if (mounted) {
        context.flow<_DealerOrderState>().complete(
              (s) => s.copyWith(createdOrderId: orderId),
            );
      }
    } on AppFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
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
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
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
                                      icon: const Icon(
                                        Icons.remove_circle_outline,
                                      ),
                                      onPressed: qty > 0
                                          ? () => _updateQty(product, -1)
                                          : null,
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
                                      icon:
                                          const Icon(Icons.add_circle_outline),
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
                      onPressed:
                          (_cart.isEmpty || _submitting) ? null : _submit,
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
