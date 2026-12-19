import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../app/di/injection.dart';
import '../../../core/errors/failures.dart';
import '../../../core/widgets/manufacturer_offer_banner_card.dart';
import '../../../data/repositories/business_repository.dart';
import '../../../data/repositories/product_repository.dart';
import '../../../data/repositories/reward_repository.dart';
import '../../../domain/enums/app_enums.dart';
import '../../../domain/models/business.dart';
import '../../../domain/models/product.dart';
import '../../auth/bloc/auth_bloc.dart';
import '../navigation/manufacturer_navigator.dart';

class _EditableSlab {
  _EditableSlab({required int days, required double discount})
      : daysCtrl = TextEditingController(text: days.toString()),
        discountCtrl = TextEditingController(
          text: discount % 1 == 0
              ? discount.toInt().toString()
              : discount.toString(),
        );

  final TextEditingController daysCtrl;
  final TextEditingController discountCtrl;

  void dispose() {
    daysCtrl.dispose();
    discountCtrl.dispose();
  }
}

class ManufacturerConfigPage extends StatefulWidget {
  const ManufacturerConfigPage({super.key});

  @override
  State<ManufacturerConfigPage> createState() => _ManufacturerConfigPageState();
}

class _ManufacturerConfigPageState extends State<ManufacturerConfigPage> {
  final _businessRepo = getIt<BusinessRepository>();
  final _productRepo = getIt<ProductRepository>();
  final _rewardRepo = getIt<RewardRepository>();
  final _navigator = getIt<ManufacturerNavigator>();

  bool _updatingKyc = false;

  // Order offer state
  bool _loadingOffer = true;
  bool _savingOffer = false;
  bool _offerEnabled = false;
  final _minBillCtrl = TextEditingController(text: '0');
  final List<_EditableSlab> _slabs = [];

  // Reward config state
  final _minRedeemCtrl = TextEditingController();
  final _maxRedeemCtrl = TextEditingController();
  final _rupeesPerPointCtrl = TextEditingController();
  bool _rewardEnabled = false;
  bool _savingReward = false;

  // Lazy-loaded product reward points list
  List<Product> _products = const [];
  bool _productsLoaded = false;
  bool _loadingProducts = false;

  @override
  void initState() {
    super.initState();
    _syncRewardFromAuth();
    _loadOffer();
  }

  @override
  void dispose() {
    _minBillCtrl.dispose();
    for (final s in _slabs) {
      s.dispose();
    }
    _minRedeemCtrl.dispose();
    _maxRedeemCtrl.dispose();
    _rupeesPerPointCtrl.dispose();
    super.dispose();
  }

  void _syncRewardFromAuth() {
    final cfg = context.read<AuthBloc>().state.rewardProgramConfig;
    if (cfg != null) {
      _rewardEnabled = cfg.isEnabled;
      _minRedeemCtrl.text = cfg.minRedeemPoints.toString();
      _maxRedeemCtrl.text = cfg.maxRedeemPoints.toString();
      _rupeesPerPointCtrl.text = cfg.rupeesPerPoint.toString();
    } else {
      _minRedeemCtrl.text = '100';
      _maxRedeemCtrl.text = '10000';
      _rupeesPerPointCtrl.text = '1.0';
    }
  }

  Future<void> _loadOffer() async {
    final business = context.read<AuthBloc>().state.primaryBusiness;
    if (business == null) {
      setState(() => _loadingOffer = false);
      return;
    }
    setState(() => _loadingOffer = true);
    try {
      final offer = await _businessRepo.getManufacturerOrderOffer(business.id);
      if (mounted) {
        setState(() {
          for (final s in _slabs) {
            s.dispose();
          }
          _slabs.clear();
          if (offer != null) {
            _offerEnabled = offer.isEnabled;
            _minBillCtrl.text = offer.minBillAmount % 1 == 0
                ? offer.minBillAmount.toInt().toString()
                : offer.minBillAmount.toString();
            for (final slab in offer.slabs) {
              _slabs.add(
                _EditableSlab(
                  days: slab.payWithinDays,
                  discount: slab.discountPercent,
                ),
              );
            }
          } else {
            _offerEnabled = false;
            _minBillCtrl.text = '50000';
            _slabs.addAll([
              _EditableSlab(days: 30, discount: 10),
              _EditableSlab(days: 40, discount: 5),
              _EditableSlab(days: 60, discount: 3),
            ]);
          }
        });
      }
    } catch (_) {
      // Keep default state if offer doesn't exist yet.
    } finally {
      if (mounted) setState(() => _loadingOffer = false);
    }
  }

  Future<void> _updateKycPolicy(Business business, KycPolicy newPolicy) async {
    if (newPolicy == business.kycPolicy) return;
    setState(() => _updatingKyc = true);
    try {
      await _businessRepo.updateBusinessKycPolicy(
        businessId: business.id,
        policy: newPolicy,
      );
      if (mounted) {
        context.read<AuthBloc>().add(const AppAuthCheckRequested());
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('KYC requirement updated to ${newPolicy.label}'),
          ),
        );
      }
    } on AppFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } finally {
      if (mounted) setState(() => _updatingKyc = false);
    }
  }

  void _addSlab({int days = 30, double discount = 5}) {
    setState(() {
      _slabs.add(_EditableSlab(days: days, discount: discount));
    });
  }

  void _removeSlab(int index) {
    setState(() {
      final removed = _slabs.removeAt(index);
      removed.dispose();
    });
  }

  List<OrderOfferSlab>? _parseValidatedSlabs({required bool showErrors}) {
    final parsed = <OrderOfferSlab>[];
    final seenDays = <int>{};
    for (var i = 0; i < _slabs.length; i++) {
      final days = int.tryParse(_slabs[i].daysCtrl.text.trim());
      final discount = double.tryParse(_slabs[i].discountCtrl.text.trim());
      if (days == null || days <= 0 || days > 365) {
        if (showErrors) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Slab #${i + 1}: Enter valid payment days (1 to 365).',
              ),
            ),
          );
        }
        return null;
      }
      if (discount == null || discount <= 0 || discount > 100) {
        if (showErrors) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Slab #${i + 1}: Enter a valid discount % (between 0 and 100).',
              ),
            ),
          );
        }
        return null;
      }
      if (!seenDays.add(days)) {
        if (showErrors) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Duplicate payment window: $days days.'),
            ),
          );
        }
        return null;
      }
      parsed.add(
        OrderOfferSlab(payWithinDays: days, discountPercent: discount),
      );
    }
    parsed.sort((a, b) => a.payWithinDays.compareTo(b.payWithinDays));
    return parsed;
  }

  Future<void> _saveOrderOffer(Business business) async {
    final minBill = double.tryParse(_minBillCtrl.text.trim());
    if (minBill == null || minBill < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter a valid minimum order bill amount (>= 0).'),
        ),
      );
      return;
    }

    if (_offerEnabled && _slabs.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Add at least one discount slab to enable offers.'),
        ),
      );
      return;
    }

    final parsedSlabs = _parseValidatedSlabs(showErrors: true);
    if (parsedSlabs == null) return;

    setState(() => _savingOffer = true);
    try {
      await _businessRepo.upsertManufacturerOrderOffer(
        businessId: business.id,
        isEnabled: _offerEnabled,
        minBillAmount: minBill,
        slabs: parsedSlabs,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Order offer discount configuration saved.'),
          ),
        );
      }
    } on AppFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } finally {
      if (mounted) setState(() => _savingOffer = false);
    }
  }

  Future<void> _saveRewardConfig(Business business) async {
    final minPts = int.tryParse(_minRedeemCtrl.text.trim());
    final maxPts = int.tryParse(_maxRedeemCtrl.text.trim());
    final rate = double.tryParse(_rupeesPerPointCtrl.text.trim());

    if (minPts == null || minPts < 1 || maxPts == null || maxPts < minPts) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Max redeemable points must be >= min (>= 1).'),
        ),
      );
      return;
    }
    if (rate == null || rate <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Rupees per point must be > 0.')),
      );
      return;
    }

    setState(() => _savingReward = true);
    try {
      final updated = await _rewardRepo.updateManufacturerConfig(
        businessId: business.id,
        isEnabled: _rewardEnabled,
        minRedeemPoints: minPts,
        maxRedeemPoints: maxPts,
        rupeesPerPoint: rate,
      );
      if (mounted) {
        context.read<AuthBloc>().add(AppAuthRewardConfigUpdated(updated));
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Reward program settings saved.')),
        );
      }
    } on AppFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } finally {
      if (mounted) setState(() => _savingReward = false);
    }
  }

  Future<void> _loadProductsForRewardPoints(
    String businessId, {
    bool force = false,
  }) async {
    if (_loadingProducts || (_productsLoaded && !force)) return;
    setState(() => _loadingProducts = true);
    try {
      final items = await _productRepo.getProducts(
        manufacturerBusinessId: businessId,
      );
      if (mounted) {
        setState(() {
          _products = items;
          _productsLoaded = true;
        });
      }
    } catch (_) {
      // Keep existing state
    } finally {
      if (mounted) setState(() => _loadingProducts = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final authState = context.watch<AuthBloc>().state;
    final business = authState.primaryBusiness;

    if (business == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Business Configuration')),
        body: const Center(child: Text('No Manufacturer business found.')),
      );
    }

    final previewSlabs = _parseValidatedSlabs(showErrors: false) ?? const [];
    final previewOffer = ManufacturerOrderOffer(
      manufacturerBusinessId: business.id,
      manufacturerName: business.businessName,
      isEnabled: _offerEnabled,
      minBillAmount: double.tryParse(_minBillCtrl.text.trim()) ?? 0,
      slabs: previewSlabs,
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Business Configuration'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
        children: [
          // 1. Aadhaar KYC Requirement
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.verified_user_outlined,
                        size: 20,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Aadhaar KYC Requirement',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      if (_updatingKyc)
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Control whether Distributors, Dealers, and Carpenters in your network must submit Aadhaar KYC before placing or fulfilling orders.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<KycPolicy>(
                      segments: KycPolicy.values
                          .map(
                            (p) => ButtonSegment<KycPolicy>(
                              value: p,
                              label: Text(p.label),
                            ),
                          )
                          .toList(),
                      selected: {business.kycPolicy},
                      onSelectionChanged: _updatingKyc
                          ? null
                          : (sel) => _updateKycPolicy(business, sel.first),
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),

          // 2. Early-Payment Order Offer Discounts
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: _loadingOffer
                  ? const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.local_offer_outlined,
                              size: 20,
                              color: theme.colorScheme.primary,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Order Offer Discounts',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text(
                            'Show Early-Payment Discount Terms',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: const Text(
                            'Display early-payment discount slabs to connected Distributors & Dealers on orders and payment reminders.',
                          ),
                          value: _offerEnabled,
                          onChanged: (v) => setState(() => _offerEnabled = v),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _minBillCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                              RegExp(r'[\d.]'),
                            ),
                          ],
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            labelText: 'Minimum Order Bill Amount (₹)',
                            hintText: 'e.g. 50000',
                            prefixIcon: Icon(Icons.currency_rupee),
                            helperText:
                                'Set 0 if offers apply regardless of invoice amount',
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Payment Window Slabs',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            TextButton.icon(
                              onPressed: () => _addSlab(
                                days: _slabs.isEmpty ? 30 : 45,
                                discount: 5,
                              ),
                              icon: const Icon(Icons.add, size: 18),
                              label: const Text('Add Slab'),
                            ),
                          ],
                        ),
                        if (_slabs.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Text(
                              'No slabs added yet. Example: Pay within 30 days → Extra 10% off.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          )
                        else
                          ...List.generate(_slabs.length, (index) {
                            final slab = _slabs[index];
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: slab.daysCtrl,
                                      keyboardType: TextInputType.number,
                                      inputFormatters: [
                                        FilteringTextInputFormatter.digitsOnly,
                                      ],
                                      onChanged: (_) => setState(() {}),
                                      decoration: const InputDecoration(
                                        labelText: 'Pay within (Days)',
                                        isDense: true,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: TextField(
                                      controller: slab.discountCtrl,
                                      keyboardType:
                                          const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                      inputFormatters: [
                                        FilteringTextInputFormatter.allow(
                                          RegExp(r'[\d.]'),
                                        ),
                                      ],
                                      onChanged: (_) => setState(() {}),
                                      decoration: const InputDecoration(
                                        labelText: 'Extra Discount (%)',
                                        isDense: true,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Remove slab',
                                    icon: Icon(
                                      Icons.delete_outline,
                                      color: theme.colorScheme.error,
                                    ),
                                    onPressed: () => _removeSlab(index),
                                  ),
                                ],
                              ),
                            );
                          }),
                        if (previewOffer.hasActiveOffers) ...[
                          const SizedBox(height: 8),
                          Text(
                            'Partner Banner Preview',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 6),
                          ManufacturerOfferBannerCard(
                            offers: [previewOffer],
                            compact: true,
                          ),
                        ],
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: _savingOffer
                                ? null
                                : () => _saveOrderOffer(business),
                            icon: const Icon(Icons.save_outlined),
                            label: Text(
                              _savingOffer
                                  ? 'Saving Offers...'
                                  : 'Save Order Offer Terms',
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ),

          // 3. Reward Program Settings (if admin allowed)
          if (authState.isRewardProgramAllowed) ...[
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.stars_outlined,
                          size: 20,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Reward Program Settings',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Enable Reward Program',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: const Text(
                        'Allow Carpenters to scan your product QR stickers and redeem points.',
                      ),
                      value: _rewardEnabled,
                      onChanged: (v) => setState(() => _rewardEnabled = v),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _minRedeemCtrl,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            decoration: const InputDecoration(
                              labelText: 'Min Redeem Points',
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: _maxRedeemCtrl,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            decoration: const InputDecoration(
                              labelText: 'Max Redeem / Request',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _rupeesPerPointCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Rupees per 1 Point (₹)',
                        helperText:
                            'Example: 1.0 = ₹1 per point, 0.5 = ₹0.50/pt',
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _savingReward
                            ? null
                            : () => _saveRewardConfig(business),
                        icon: const Icon(Icons.save_outlined),
                        label: Text(
                          _savingReward
                              ? 'Saving...'
                              : 'Save Reward Settings',
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Divider(height: 1),
                    Theme(
                      data: theme.copyWith(dividerColor: Colors.transparent),
                      child: ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        title: Text(
                          'Product Reward Points',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        subtitle: Text(
                          'Review or update default scan points per product',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        onExpansionChanged: (expanded) {
                          if (expanded) {
                            _loadProductsForRewardPoints(business.id);
                          }
                        },
                        children: [
                          if (_loadingProducts)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 16),
                              child: Center(child: CircularProgressIndicator()),
                            )
                          else if (_products.isEmpty)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Text(
                                'No products added yet.',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            )
                          else
                            ..._products.map(
                              (p) => ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                title: Text(p.formattedDisplayName),
                                subtitle: Text(
                                  p.rewardPoints > 0
                                      ? '${p.rewardPoints} pts per scan'
                                      : 'No reward points set',
                                ),
                                trailing: const Icon(
                                  Icons.edit_outlined,
                                  size: 18,
                                ),
                                onTap: () async {
                                  final res = await _navigator.openProductEditor(
                                    context,
                                    manufacturerBusinessId: business.id,
                                    existingProduct: p,
                                  );
                                  if (res?.saved == true && mounted) {
                                    _loadProductsForRewardPoints(
                                      business.id,
                                      force: true,
                                    );
                                  }
                                },
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
