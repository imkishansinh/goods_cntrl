import 'package:equatable/equatable.dart';
import 'package:flow_builder/flow_builder.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/injection.dart';
import '../../../core/errors/failures.dart';
import '../../../core/utils/external_launcher.dart';
import '../../../core/utils/text_input_rules.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../../../data/repositories/business_repository.dart';
import '../../../data/repositories/order_repository.dart';
import '../../../data/repositories/product_repository.dart';
import '../../../domain/models/business.dart';
import '../../../domain/models/order.dart';
import '../../../domain/models/product.dart';
import '../../products/view/product_detail_page.dart';
import '../launcher/carpenter_order_launcher.dart';

class _CarpenterOrderState extends Equatable {
  const _CarpenterOrderState({
    this.distributor,
    this.manufacturerBusinessId,
    this.items = const [],
    this.notes,
    this.guestName,
    this.guestMobile,
    this.guestAddress,
    this.guestPincode,
    this.guestNotes,
    this.guestStepDone = false,
    this.createdOrderId,
  });

  final Business? distributor;
  final String? manufacturerBusinessId;
  final List<OrderItemDraft> items;
  final String? notes;
  final String? guestName;
  final String? guestMobile;
  final String? guestAddress;
  final String? guestPincode;
  final String? guestNotes;
  final bool guestStepDone;
  final String? createdOrderId;

  _CarpenterOrderState copyWith({
    Business? distributor,
    String? manufacturerBusinessId,
    List<OrderItemDraft>? items,
    String? notes,
    String? guestName,
    String? guestMobile,
    String? guestAddress,
    String? guestPincode,
    String? guestNotes,
    bool? guestStepDone,
    String? createdOrderId,
  }) {
    return _CarpenterOrderState(
      distributor: distributor ?? this.distributor,
      manufacturerBusinessId:
          manufacturerBusinessId ?? this.manufacturerBusinessId,
      items: items ?? this.items,
      notes: notes ?? this.notes,
      guestName: guestName ?? this.guestName,
      guestMobile: guestMobile ?? this.guestMobile,
      guestAddress: guestAddress ?? this.guestAddress,
      guestPincode: guestPincode ?? this.guestPincode,
      guestNotes: guestNotes ?? this.guestNotes,
      guestStepDone: guestStepDone ?? this.guestStepDone,
      createdOrderId: createdOrderId ?? this.createdOrderId,
    );
  }

  @override
  List<Object?> get props => [
        distributor,
        manufacturerBusinessId,
        items,
        notes,
        guestName,
        guestMobile,
        guestAddress,
        guestPincode,
        guestNotes,
        guestStepDone,
        createdOrderId,
      ];
}

class CarpenterOrderFlowPage extends StatelessWidget {
  const CarpenterOrderFlowPage({super.key, required this.args});

  final CarpenterOrderArgs args;

  @override
  Widget build(BuildContext context) {
    return FlowBuilder<_CarpenterOrderState>(
      state: const _CarpenterOrderState(),
      onComplete: (state) {
        context.pop(
          CarpenterOrderResult(
            created: state.createdOrderId != null,
            orderId: state.createdOrderId,
          ),
        );
      },
      onGeneratePages: (state, pages) => [
        MaterialPage(
          child: _SelectDistributorAndItemsStep(
            carpenterUserId: args.carpenterUserId,
            initialProduct: args.initialProduct,
          ),
        ),
        if (state.distributor != null && state.items.isNotEmpty)
          MaterialPage(
            child: _GuestReferenceStep(flowState: state),
          ),
        if (state.guestStepDone)
          MaterialPage(
            child: _ReviewOrderStep(
              carpenterUserId: args.carpenterUserId,
              flowState: state,
            ),
          ),
      ],
    );
  }
}

class _SelectDistributorAndItemsStep extends StatefulWidget {
  const _SelectDistributorAndItemsStep({
    required this.carpenterUserId,
    this.initialProduct,
  });

  final String carpenterUserId;
  final Product? initialProduct;

  @override
  State<_SelectDistributorAndItemsStep> createState() =>
      _SelectDistributorAndItemsStepState();
}

class _SelectDistributorAndItemsStepState
    extends State<_SelectDistributorAndItemsStep> {
  final _businessRepo = getIt<BusinessRepository>();
  final _productRepo = getIt<ProductRepository>();

  List<Business> _distributors = const [];
  List<Product> _products = const [];
  Business? _selectedDistributor;
  String? _selectedManufacturerId;
  final Map<String, OrderItemDraft> _cart = {};
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.initialProduct != null) {
      final p = widget.initialProduct!;
      _selectedManufacturerId = p.manufacturerBusinessId;
      _cart[p.id] = OrderItemDraft(
        productId: p.id,
        productName: p.name,
        quantity: 1,
        unit: p.unit,
      );
    }
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _businessRepo.getConnectedDistributorsForCarpenter(widget.carpenterUserId),
        _productRepo.getProducts(activeOnly: true),
      ]);
      final dists = results[0] as List<Business>;
      final prods = results[1] as List<Product>;
      if (mounted) {
        setState(() {
          _distributors = dists;
          _products = prods;
          if (dists.isNotEmpty) _selectedDistributor = dists.first;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _updateQty(Product product, double delta) {
    setState(() {
      if (_selectedManufacturerId != null &&
          _selectedManufacturerId != product.manufacturerBusinessId &&
          _cart.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('One order can only include products from one Manufacturer.'),
          ),
        );
        return;
      }

      final existing = _cart[product.id];
      final nextQty = (existing?.quantity ?? 0) + delta;
      if (nextQty <= 0) {
        _cart.remove(product.id);
        if (_cart.isEmpty) _selectedManufacturerId = null;
      } else {
        _selectedManufacturerId = product.manufacturerBusinessId;
        _cart[product.id] = OrderItemDraft(
          productId: product.id,
          productName: product.name,
          quantity: nextQty,
          unit: product.unit,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Step 1: Select Products')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? EmptyStateView(
                  icon: Icons.error_outline,
                  title: 'Failed to load catalog',
                  subtitle: _error,
                  action: OutlinedButton(onPressed: _load, child: const Text('Retry')),
                )
              : _distributors.isEmpty
                  ? const EmptyStateView(
                      icon: Icons.storefront_outlined,
                      title: 'No connected Distributors',
                      subtitle: 'Connect to a Distributor via invite code in Profile.',
                    )
                  : Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                          child: DropdownButtonFormField<Business>(
                            initialValue: _selectedDistributor,
                            decoration: const InputDecoration(
                              labelText: 'Order via Distributor *',
                            ),
                            items: _distributors
                                .map(
                                  (d) => DropdownMenuItem(
                                    value: d,
                                    child: Text(d.businessName),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) =>
                                setState(() => _selectedDistributor = v),
                          ),
                        ),
                        Expanded(
                          child: _products.isEmpty
                              ? const EmptyStateView(
                                  icon: Icons.inventory_2_outlined,
                                  title: 'No products available',
                                )
                              : ListView.separated(
                                  padding: const EdgeInsets.all(16),
                                  itemCount: _products.length,
                                  separatorBuilder: (_, _) =>
                                      const SizedBox(height: 10),
                                  itemBuilder: (context, index) {
                                    final product = _products[index];
                                    final qty = _cart[product.id]?.quantity ?? 0;
                                    return Card(
                                      child: ListTile(
                                        onTap: () => context.push(
                                          ProductDetailPage.routePath,
                                          extra: ProductDetailArgs(
                                            product: product,
                                          ),
                                        ),
                                        title: Text(
                                          product.name,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        subtitle: Text(
                                          [
                                            if (product.manufacturerName != null)
                                              product.manufacturerName!,
                                            if (product.unit != null)
                                              'Unit: ${product.unit}',
                                          ].join(' • '),
                                        ),
                                        trailing: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            IconButton(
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
                                                fontSize: 16,
                                              ),
                                            ),
                                            IconButton(
                                              icon: const Icon(
                                                Icons.add_circle_outline,
                                              ),
                                              onPressed: () =>
                                                  _updateQty(product, 1),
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
                              onPressed: (_selectedDistributor != null &&
                                      _selectedManufacturerId != null &&
                                      _cart.isNotEmpty)
                                  ? () => context
                                      .flow<_CarpenterOrderState>()
                                      .update(
                                        (s) => s.copyWith(
                                          distributor: _selectedDistributor,
                                          manufacturerBusinessId:
                                              _selectedManufacturerId,
                                          items: _cart.values.toList(),
                                        ),
                                      )
                                  : null,
                              child: Text(
                                'Next: Guest Reference (${_cart.length} items)',
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
    );
  }
}

class _GuestReferenceStep extends StatefulWidget {
  const _GuestReferenceStep({required this.flowState});

  final _CarpenterOrderState flowState;

  @override
  State<_GuestReferenceStep> createState() => _GuestReferenceStepState();
}

class _GuestReferenceStepState extends State<_GuestReferenceStep> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _mobileCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _pincodeCtrl = TextEditingController();
  final _orderNotesCtrl = TextEditingController();

  @override
  void dispose() {
    _nameCtrl.dispose();
    _mobileCtrl.dispose();
    _addressCtrl.dispose();
    _pincodeCtrl.dispose();
    _orderNotesCtrl.dispose();
    super.dispose();
  }

  void _continue() {
    if (!_formKey.currentState!.validate()) return;
    context.flow<_CarpenterOrderState>().update(
          (s) => s.copyWith(
            guestName: _nameCtrl.text.trim(),
            guestMobile: _mobileCtrl.text.trim(),
            guestAddress: _addressCtrl.text.trim(),
            guestPincode: _pincodeCtrl.text.trim(),
            notes: _orderNotesCtrl.text.trim(),
            guestStepDone: true,
          ),
        );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Step 2: Guest & Notes (Optional)')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            TextFormField(
              controller: _nameCtrl,
              textCapitalization: TextCapitalization.words,
              inputFormatters: [TextInputRules.personNameFormatter],
              decoration: const InputDecoration(
                labelText: 'Guest / Customer Name (Optional)',
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _mobileCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Guest Mobile (Optional)',
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _addressCtrl,
              maxLines: 2,
              inputFormatters: [TextInputRules.addressOrNotesFormatter],
              decoration: const InputDecoration(
                labelText: 'Guest Site Address (Optional)',
                prefixIcon: Icon(Icons.location_on_outlined),
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _pincodeCtrl,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(6),
              ],
              decoration: const InputDecoration(
                labelText: 'Guest Pincode (Required if address given)',
                hintText: '6-digit pincode',
                prefixIcon: Icon(Icons.pin_drop_outlined),
              ),
              validator: (v) => validatePincode(
                v,
                required: _addressCtrl.text.trim().isNotEmpty,
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _orderNotesCtrl,
              maxLines: 2,
              inputFormatters: [TextInputRules.addressOrNotesFormatter],
              decoration: const InputDecoration(
                labelText: 'Order Notes for Distributor (Optional)',
              ),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _continue,
              child: const Text('Next: Review Order'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReviewOrderStep extends StatefulWidget {
  const _ReviewOrderStep({
    required this.carpenterUserId,
    required this.flowState,
  });

  final String carpenterUserId;
  final _CarpenterOrderState flowState;

  @override
  State<_ReviewOrderStep> createState() => _ReviewOrderStepState();
}

class _ReviewOrderStepState extends State<_ReviewOrderStep> {
  final _orderRepo = getIt<OrderRepository>();
  bool _submitting = false;

  Future<void> _submit() async {
    setState(() => _submitting = true);
    try {
      final s = widget.flowState;
      final orderId = await _orderRepo.createOrder(
        manufacturerBusinessId: s.manufacturerBusinessId!,
        distributorBusinessId: s.distributor!.id,
        carpenterUserId: widget.carpenterUserId,
        items: s.items,
        notes: s.notes,
        guestName: s.guestName,
        guestMobile: s.guestMobile,
        guestAddress: s.guestAddress,
        guestPincode: s.guestPincode,
      );
      if (mounted) {
        context.flow<_CarpenterOrderState>().complete(
              (cur) => cur.copyWith(createdOrderId: orderId),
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
    final s = widget.flowState;
    return Scaffold(
      appBar: AppBar(title: const Text('Step 3: Review & Submit')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.storefront_outlined),
              title: const Text('Distributor'),
              subtitle: Text(s.distributor?.businessName ?? '-'),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Items',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                  const SizedBox(height: 8),
                  ...s.items.map(
                    (i) => Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        children: [
                          Expanded(child: Text(i.productName)),
                          Text(
                            'x ${i.quantity.toStringAsFixed(0)}'
                            '${i.unit != null ? ' ${i.unit}' : ''}',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (s.guestName != null && s.guestName!.isNotEmpty) ...[
            const SizedBox(height: 12),
            Card(
              child: ListTile(
                leading: const Icon(Icons.person_outline),
                title: Text('Guest: ${s.guestName}'),
                subtitle: Text(
                  [
                    if (s.guestMobile != null && s.guestMobile!.isNotEmpty)
                      s.guestMobile!,
                    if (s.guestAddress != null && s.guestAddress!.isNotEmpty)
                      '${s.guestAddress!}${(s.guestPincode != null && s.guestPincode!.isNotEmpty) ? ' - ${s.guestPincode!}' : ''}',
                  ].join(' • '),
                ),
              ),
            ),
          ],
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _submitting ? null : _submit,
            child: _submitting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Place Order Request'),
          ),
        ],
      ),
    );
  }
}
