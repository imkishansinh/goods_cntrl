import 'package:equatable/equatable.dart';
import 'package:flow_builder/flow_builder.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/injection.dart';
import '../../../core/errors/failures.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../../../data/repositories/business_repository.dart';
import '../../../data/repositories/order_repository.dart';
import '../../../data/repositories/product_repository.dart';
import '../../../domain/enums/app_enums.dart';
import '../../../domain/models/business.dart';
import '../../../domain/models/order.dart';
import '../../../domain/models/product.dart';
import '../../../domain/models/user_profile.dart';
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
      onGeneratePages: (state, pages) => [
        MaterialPage(
          child: _SelectCarpenterAndMfgStep(
            distributorBusinessId: args.distributorBusinessId,
          ),
        ),
        if (state.carpenter != null && state.manufacturer != null)
          MaterialPage(
            child: _SelectProductsStep(
              distributorBusinessId: args.distributorBusinessId,
              carpenter: state.carpenter!,
              manufacturer: state.manufacturer!,
            ),
          ),
      ],
    );
  }
}

class _SelectCarpenterAndMfgStep extends StatefulWidget {
  const _SelectCarpenterAndMfgStep({required this.distributorBusinessId});

  final String distributorBusinessId;

  @override
  State<_SelectCarpenterAndMfgStep> createState() =>
      _SelectCarpenterAndMfgStepState();
}

class _SelectCarpenterAndMfgStepState extends State<_SelectCarpenterAndMfgStep> {
  final _businessRepo = getIt<BusinessRepository>();
  List<UserProfile> _carpenters = const [];
  List<Business> _manufacturers = const [];
  UserProfile? _selectedCarpenter;
  Business? _selectedManufacturer;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _businessRepo.getInvitedCarpentersForDistributor(widget.distributorBusinessId),
        _businessRepo.getManufacturerConnectionsForDistributor(
          widget.distributorBusinessId,
        ),
      ]);
      final carpenters = results[0] as List<UserProfile>;
      final conns = results[1] as List<ManufacturerDistributorConnection>;
      final activeMfgs = conns
          .where((c) => c.status == AccessStatus.active && c.manufacturerBusiness != null)
          .map((c) => c.manufacturerBusiness!)
          .toList();

      if (mounted) {
        setState(() {
          _carpenters = carpenters;
          _manufacturers = activeMfgs;
          if (activeMfgs.length == 1) _selectedManufacturer = activeMfgs.first;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Order on Behalf of Carpenter')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? EmptyStateView(
                  icon: Icons.error_outline,
                  title: 'Failed to load data',
                  subtitle: _error,
                  action: OutlinedButton(onPressed: _load, child: const Text('Retry')),
                )
              : _carpenters.isEmpty
                  ? const EmptyStateView(
                      icon: Icons.person_add_alt_1_outlined,
                      title: 'No invited Carpenters yet',
                      subtitle:
                          'Share your Distributor invite QR code to onboard Carpenters first.',
                    )
                  : ListView(
                      padding: const EdgeInsets.all(20),
                      children: [
                        DropdownButtonFormField<UserProfile>(
                          initialValue: _selectedCarpenter,
                          decoration: const InputDecoration(
                            labelText: 'Select Carpenter *',
                          ),
                          items: _carpenters
                              .map(
                                (c) => DropdownMenuItem(
                                  value: c,
                                  child: Text('${c.displayName} (${c.mobile})'),
                                ),
                              )
                              .toList(),
                          onChanged: (v) => setState(() => _selectedCarpenter = v),
                        ),
                        const SizedBox(height: 16),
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
                          onPressed: (_selectedCarpenter != null &&
                                  _selectedManufacturer != null)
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
    required this.carpenter,
    required this.manufacturer,
  });

  final String distributorBusinessId;
  final UserProfile carpenter;
  final Business manufacturer;

  @override
  State<_SelectProductsStep> createState() => _SelectProductsStepState();
}

class _SelectProductsStepState extends State<_SelectProductsStep> {
  final _productRepo = getIt<ProductRepository>();
  final _orderRepo = getIt<OrderRepository>();
  final _notesCtrl = TextEditingController();

  List<Product> _products = const [];
  final Map<String, OrderItemDraft> _cart = {};
  bool _loading = true;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _loadProducts();
  }

  @override
  void dispose() {
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadProducts() async {
    try {
      final list = await _productRepo.getProducts(
        manufacturerBusinessId: widget.manufacturer.id,
        activeOnly: true,
      );
      if (mounted) setState(() => _products = list);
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
          productName: product.name,
          quantity: nextQty,
          unit: product.unit,
        );
      }
    });
  }

  Future<void> _submit() async {
    if (_cart.isEmpty) return;
    setState(() => _submitting = true);
    try {
      final orderId = await _orderRepo.createOrder(
        manufacturerBusinessId: widget.manufacturer.id,
        distributorBusinessId: widget.distributorBusinessId,
        carpenterUserId: widget.carpenter.id,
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
    return Scaffold(
      appBar: AppBar(title: Text('Products — ${widget.manufacturer.businessName}')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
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
                                decoration: const InputDecoration(
                                  labelText: 'Order Notes (Optional)',
                                ),
                              );
                            }
                            final product = _products[index];
                            final qty = _cart[product.id]?.quantity ?? 0;
                            return Card(
                              child: ListTile(
                                title: Text(
                                  product.name,
                                  style: const TextStyle(fontWeight: FontWeight.w600),
                                ),
                                subtitle: product.unit != null
                                    ? Text('Unit: ${product.unit}')
                                    : null,
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      icon: const Icon(Icons.remove_circle_outline),
                                      onPressed:
                                          qty > 0 ? () => _updateQty(product, -1) : null,
                                    ),
                                    Text(
                                      qty.toStringAsFixed(0),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 16,
                                      ),
                                    ),
                                    IconButton(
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
