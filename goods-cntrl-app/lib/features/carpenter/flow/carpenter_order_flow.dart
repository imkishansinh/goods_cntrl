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
    this.partner,
    this.manufacturerBusinessId,
    this.items = const [],
    this.notes,
    this.guestName,
    this.guestMobile,
    this.guestAddress,
    this.guestPincode,
    this.guestStepDone = false,
    this.createdOrderId,
  });

  final CarpenterOrderPartner? partner;
  final String? manufacturerBusinessId;
  final List<OrderItemDraft> items;
  final String? notes;
  final String? guestName;
  final String? guestMobile;
  final String? guestAddress;
  final String? guestPincode;
  final bool guestStepDone;
  final String? createdOrderId;

  _CarpenterOrderState copyWith({
    CarpenterOrderPartner? partner,
    String? manufacturerBusinessId,
    List<OrderItemDraft>? items,
    String? notes,
    String? guestName,
    String? guestMobile,
    String? guestAddress,
    String? guestPincode,
    bool? guestStepDone,
    String? createdOrderId,
  }) {
    return _CarpenterOrderState(
      partner: partner ?? this.partner,
      manufacturerBusinessId:
          manufacturerBusinessId ?? this.manufacturerBusinessId,
      items: items ?? this.items,
      notes: notes ?? this.notes,
      guestName: guestName ?? this.guestName,
      guestMobile: guestMobile ?? this.guestMobile,
      guestAddress: guestAddress ?? this.guestAddress,
      guestPincode: guestPincode ?? this.guestPincode,
      guestStepDone: guestStepDone ?? this.guestStepDone,
      createdOrderId: createdOrderId ?? this.createdOrderId,
    );
  }

  @override
  List<Object?> get props => [
        partner,
        manufacturerBusinessId,
        items,
        notes,
        guestName,
        guestMobile,
        guestAddress,
        guestPincode,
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
          child: _SelectPartnerAndItemsStep(
            carpenterUserId: args.carpenterUserId,
            initialProduct: args.initialProduct,
          ),
        ),
        if (state.partner != null && state.items.isNotEmpty)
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

class _SelectPartnerAndItemsStep extends StatefulWidget {
  const _SelectPartnerAndItemsStep({
    required this.carpenterUserId,
    this.initialProduct,
  });

  final String carpenterUserId;
  final Product? initialProduct;

  @override
  State<_SelectPartnerAndItemsStep> createState() =>
      _SelectPartnerAndItemsStepState();
}

class _SelectPartnerAndItemsStepState
    extends State<_SelectPartnerAndItemsStep> {
  final _businessRepo = getIt<BusinessRepository>();
  final _productRepo = getIt<ProductRepository>();

  List<CarpenterOrderPartner> _partners = const [];
  List<Product> _products = const [];
  CarpenterOrderPartner? _selectedPartner;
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
        productName: p.formattedDisplayName,
        quantity: 1,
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
        _businessRepo.getCarpenterOrderPartners(),
        _productRepo.getProducts(activeOnly: true),
      ]);
      final partners = results[0] as List<CarpenterOrderPartner>;
      final prods = results[1] as List<Product>;
      if (mounted) {
        setState(() {
          _partners = partners;
          _products = prods;
          if (partners.isNotEmpty) {
            if (_selectedManufacturerId != null) {
              _selectedPartner = partners.firstWhere(
                (p) => p.manufacturerIds.contains(_selectedManufacturerId),
                orElse: () => partners.first,
              );
            } else {
              _selectedPartner = partners.first;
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

  void _onPartnerChanged(CarpenterOrderPartner? next) {
    setState(() {
      _selectedPartner = next;
      if (next != null &&
          _selectedManufacturerId != null &&
          !next.manufacturerIds.contains(_selectedManufacturerId)) {
        _cart.clear();
        _selectedManufacturerId = null;
      }
    });
  }

  void _updateQty(Product product, double delta) {
    setState(() {
      if (_selectedManufacturerId != null &&
          _selectedManufacturerId != product.manufacturerBusinessId &&
          _cart.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'One order can only include products from one Manufacturer.',
            ),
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
          productName: product.formattedDisplayName,
          quantity: nextQty,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final visibleProducts = _selectedPartner == null
        ? _products
        : _products
            .where(
              (p) => _selectedPartner!.manufacturerIds.contains(
                p.manufacturerBusinessId,
              ),
            )
            .toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Step 1: Select Products')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? EmptyStateView(
                  icon: Icons.error_outline,
                  title: 'Failed to load catalog',
                  subtitle: _error,
                  action: OutlinedButton(
                    onPressed: _load,
                    child: const Text('Retry'),
                  ),
                )
              : _partners.isEmpty
                  ? const EmptyStateView(
                      icon: Icons.storefront_outlined,
                      title: 'No connected Dealers or Distributors',
                      subtitle:
                          'Connect to a Dealer or Distributor via invite code in Profile.',
                    )
                  : Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                          child: DropdownButtonFormField<CarpenterOrderPartner>(
                            initialValue: _selectedPartner,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Order via Dealer / Distributor *',
                            ),
                            items: _partners
                                .map(
                                  (p) => DropdownMenuItem(
                                    value: p,
                                    child: Text(
                                      p.displayLabel,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: _onPartnerChanged,
                          ),
                        ),
                        Expanded(
                          child: visibleProducts.isEmpty
                              ? const EmptyStateView(
                                  icon: Icons.inventory_2_outlined,
                                  title: 'No products available',
                                  subtitle:
                                      'No active products found for this partner.',
                                )
                              : ListView.separated(
                                  padding: const EdgeInsets.all(16),
                                  itemCount: visibleProducts.length,
                                  separatorBuilder: (_, _) =>
                                      const SizedBox(height: 10),
                                  itemBuilder: (context, index) {
                                    final product = visibleProducts[index];
                                    final qty =
                                        _cart[product.id]?.quantity ?? 0;
                                    final showMfgName = visibleProducts
                                            .map(
                                              (p) => p.manufacturerBusinessId,
                                            )
                                            .toSet()
                                            .length >
                                        1;
                                    return Card(
                                      child: ListTile(
                                        onTap: () => context.push(
                                          ProductDetailPage.routePath,
                                          extra: ProductDetailArgs(
                                            product: product,
                                          ),
                                        ),
                                        title: Text(
                                          product.formattedDisplayName,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodyMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.w600,
                                              ),
                                        ),
                                        subtitle: (showMfgName &&
                                                product.manufacturerName !=
                                                    null)
                                            ? Text(
                                                product.manufacturerName!,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodySmall,
                                              )
                                            : null,
                                        trailing: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            IconButton(
                                              visualDensity:
                                                  VisualDensity.compact,
                                              icon: const Icon(
                                                Icons.remove_circle_outline,
                                              ),
                                              onPressed: qty > 0
                                                  ? () =>
                                                      _updateQty(product, -1)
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
                                              visualDensity:
                                                  VisualDensity.compact,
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
                              onPressed: (_selectedPartner != null &&
                                      _selectedManufacturerId != null &&
                                      _cart.isNotEmpty)
                                  ? () => context
                                      .flow<_CarpenterOrderState>()
                                      .update(
                                        (s) => s.copyWith(
                                          partner: _selectedPartner,
                                          manufacturerBusinessId:
                                              _selectedManufacturerId,
                                          items: _cart.values.toList(),
                                        ),
                                      )
                                  : null,
                              child: Text(
                                'Next: Customer Details (${_cart.length} items)',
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
  void initState() {
    super.initState();
    final s = widget.flowState;
    _nameCtrl.text = s.guestName ?? '';
    _mobileCtrl.text = s.guestMobile ?? '';
    _addressCtrl.text = s.guestAddress ?? '';
    _pincodeCtrl.text = s.guestPincode ?? '';
    _orderNotesCtrl.text = s.notes ?? '';
  }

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
    final partnerRole = widget.flowState.partner?.partnerBusinessType.label ??
        'Partner';
    return Scaffold(
      appBar: AppBar(title: const Text('Step 2: Customer / Guest Details *')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              'Enter the site customer details for this order. Note: Customer details are kept confidential and are not visible to Dealers or Distributors.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _nameCtrl,
              textCapitalization: TextCapitalization.words,
              inputFormatters: [TextInputRules.personNameFormatter],
              decoration: const InputDecoration(
                labelText: 'Customer / Guest Name *',
                prefixIcon: Icon(Icons.person_outline),
              ),
              validator: (v) => TextInputRules.validate(
                v,
                allowedPattern: TextInputRules.personNameAllowed,
                fieldName: 'Customer name',
                required: true,
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _mobileCtrl,
              keyboardType: TextInputType.phone,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[\d+\- ]')),
                LengthLimitingTextInputFormatter(15),
              ],
              decoration: const InputDecoration(
                labelText: 'Customer / Guest Mobile *',
                prefixIcon: Icon(Icons.phone_outlined),
              ),
              validator: (v) {
                final digits = (v ?? '').replaceAll(RegExp(r'\D'), '');
                if (digits.isEmpty) return 'Customer mobile is required';
                if (digits.length < 8) {
                  return 'Enter a valid mobile number (at least 8 digits)';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _addressCtrl,
              maxLines: 2,
              inputFormatters: [TextInputRules.addressOrNotesFormatter],
              decoration: const InputDecoration(
                labelText: 'Customer Site Address *',
                prefixIcon: Icon(Icons.location_on_outlined),
              ),
              validator: (v) => (v == null || v.trim().isEmpty)
                  ? 'Customer site address is required'
                  : null,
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
                labelText: 'Customer Site Pincode *',
                hintText: '6-digit pincode',
                prefixIcon: Icon(Icons.pin_drop_outlined),
              ),
              validator: (v) => validatePincode(v, required: true),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _orderNotesCtrl,
              maxLines: 2,
              inputFormatters: [TextInputRules.addressOrNotesFormatter],
              decoration: InputDecoration(
                labelText: 'Order Notes for $partnerRole (Optional)',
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
      final partner = s.partner!;
      final orderId = await _orderRepo.createOrder(
        manufacturerBusinessId: s.manufacturerBusinessId!,
        distributorBusinessId: partner.upstreamDistributorId,
        dealerBusinessId: partner.isDealer ? partner.partnerBusinessId : null,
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
    final s = widget.flowState;
    final partner = s.partner;
    return Scaffold(
      appBar: AppBar(title: const Text('Step 3: Review & Submit')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.storefront_outlined),
              title: Text(partner?.isDealer == true ? 'Dealer' : 'Distributor'),
              subtitle: Text(partner?.displayLabel ?? '-'),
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
                          const SizedBox(width: 8),
                          Text(
                            'x ${i.quantity.toStringAsFixed(0)}',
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
                title: Text('Customer: ${s.guestName}'),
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
