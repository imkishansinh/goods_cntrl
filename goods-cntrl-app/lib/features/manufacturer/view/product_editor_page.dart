import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/injection.dart';
import '../../../core/errors/failures.dart';
import '../../../core/utils/external_launcher.dart';
import '../../../core/utils/text_input_rules.dart';
import '../../../data/repositories/product_repository.dart';
import '../../auth/bloc/auth_bloc.dart';
import '../launcher/product_editor_launcher.dart';

class ProductEditorPage extends StatefulWidget {
  const ProductEditorPage({super.key, required this.args});

  final ProductEditorArgs args;

  @override
  State<ProductEditorPage> createState() => _ProductEditorPageState();
}

class _ProductEditorPageState extends State<ProductEditorPage> {
  static const _dimensionPresets = ['8×4 ft', '7×4 ft', '8×3 ft', '6×4 ft'];
  static const _thicknessPresets = [
    '0.8 mm',
    '1.0 mm',
    '1.25 mm',
    '1.5 mm',
    '18 mm',
  ];

  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _skuCtrl = TextEditingController();
  final _unitCtrl = TextEditingController();
  final _dimensionCtrl = TextEditingController();
  final _thicknessCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _pdfUrlCtrl = TextEditingController();
  final _rewardPointsCtrl = TextEditingController();
  bool _isActive = true;
  bool _saving = false;

  final _productRepo = getIt<ProductRepository>();

  bool get _isEditing => widget.args.existingProduct != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.args.existingProduct;
    if (existing != null) {
      _nameCtrl.text = existing.name;
      _skuCtrl.text = existing.sku ?? '';
      _unitCtrl.text = existing.unit ?? '';
      _dimensionCtrl.text = existing.dimension ?? '';
      _thicknessCtrl.text = existing.thickness ?? '';
      _descCtrl.text = existing.description ?? '';
      _pdfUrlCtrl.text = existing.pdfUrl ?? '';
      _rewardPointsCtrl.text = existing.rewardPoints.toString();
      _isActive = existing.isActive;
    } else {
      _rewardPointsCtrl.text = '0';
    }
    _dimensionCtrl.addListener(_onSpecChanged);
    _thicknessCtrl.addListener(_onSpecChanged);
  }

  void _onSpecChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _dimensionCtrl.removeListener(_onSpecChanged);
    _thicknessCtrl.removeListener(_onSpecChanged);
    _nameCtrl.dispose();
    _skuCtrl.dispose();
    _unitCtrl.dispose();
    _dimensionCtrl.dispose();
    _thicknessCtrl.dispose();
    _descCtrl.dispose();
    _pdfUrlCtrl.dispose();
    _rewardPointsCtrl.dispose();
    super.dispose();
  }

  void _togglePreset(TextEditingController ctrl, String preset) {
    final current = ctrl.text.trim();
    if (current.toLowerCase() == preset.toLowerCase()) {
      ctrl.clear();
    } else {
      ctrl.text = preset;
      ctrl.selection = TextSelection.fromPosition(
        TextPosition(offset: preset.length),
      );
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final rewardPts = int.tryParse(_rewardPointsCtrl.text.trim()) ?? 0;
      final product = _isEditing
          ? await _productRepo.updateProduct(
              productId: widget.args.existingProduct!.id,
              name: _nameCtrl.text,
              sku: _skuCtrl.text,
              unit: _unitCtrl.text,
              dimension: _dimensionCtrl.text,
              thickness: _thicknessCtrl.text,
              description: _descCtrl.text,
              pdfUrl: _pdfUrlCtrl.text,
              rewardPoints: rewardPts,
              isActive: _isActive,
            )
          : await _productRepo.createProduct(
              manufacturerBusinessId: widget.args.manufacturerBusinessId,
              name: _nameCtrl.text,
              sku: _skuCtrl.text,
              unit: _unitCtrl.text,
              dimension: _dimensionCtrl.text,
              thickness: _thicknessCtrl.text,
              description: _descCtrl.text,
              pdfUrl: _pdfUrlCtrl.text,
              rewardPoints: rewardPts,
            );
      if (mounted) {
        context.pop(ProductEditorResult(saved: true, product: product));
      }
    } on AppFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final currentDimension = _dimensionCtrl.text.trim().toLowerCase();
    final currentThickness = _thicknessCtrl.text.trim().toLowerCase();

    return Scaffold(
      appBar: AppBar(title: Text(_isEditing ? 'Edit Product' : 'Add Product')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            TextFormField(
              controller: _nameCtrl,
              textCapitalization: TextCapitalization.words,
              inputFormatters: [TextInputRules.businessOrProductNameFormatter],
              decoration: const InputDecoration(
                labelText: 'Product Name *',
                hintText: 'e.g. LaminateXPremium',
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Product name is required' : null,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _skuCtrl,
                    inputFormatters: [TextInputRules.codeFormatter],
                    decoration: const InputDecoration(
                      labelText: 'SKU / Code',
                      hintText: 'e.g. LAM-001',
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _unitCtrl,
                    inputFormatters: [
                      TextInputRules.businessOrProductNameFormatter,
                    ],
                    decoration: const InputDecoration(
                      labelText: 'Unit',
                      hintText: 'e.g. Sheet, Box',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Optional Specifications Card with 1-tap quick presets
            Card(
              elevation: 0,
              color: theme.colorScheme.surfaceContainerLow,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(
                  color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.tune_outlined,
                          size: 18,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Specifications (Optional)',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _dimensionCtrl,
                      inputFormatters: [TextInputRules.specificationFormatter],
                      decoration: InputDecoration(
                        labelText: 'Dimension',
                        hintText: 'e.g. 8×4 ft',
                        prefixIcon: const Icon(Icons.straighten_outlined),
                        suffixIcon: _dimensionCtrl.text.isNotEmpty
                            ? IconButton(
                                tooltip: 'Clear dimension',
                                icon: const Icon(Icons.close, size: 18),
                                onPressed: _dimensionCtrl.clear,
                              )
                            : null,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        for (final preset in _dimensionPresets)
                          ChoiceChip(
                            label: Text(preset),
                            visualDensity: VisualDensity.compact,
                            selected: currentDimension == preset.toLowerCase(),
                            onSelected: (_) =>
                                _togglePreset(_dimensionCtrl, preset),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _thicknessCtrl,
                      inputFormatters: [TextInputRules.specificationFormatter],
                      decoration: InputDecoration(
                        labelText: 'Thickness',
                        hintText: 'e.g. 1.0 mm',
                        prefixIcon: const Icon(Icons.layers_outlined),
                        suffixIcon: _thicknessCtrl.text.isNotEmpty
                            ? IconButton(
                                tooltip: 'Clear thickness',
                                icon: const Icon(Icons.close, size: 18),
                                onPressed: _thicknessCtrl.clear,
                              )
                            : null,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        for (final preset in _thicknessPresets)
                          ChoiceChip(
                            label: Text(preset),
                            visualDensity: VisualDensity.compact,
                            selected: currentThickness == preset.toLowerCase(),
                            onSelected: (_) =>
                                _togglePreset(_thicknessCtrl, preset),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),
            TextFormField(
              controller: _descCtrl,
              maxLines: 3,
              inputFormatters: [TextInputRules.addressOrNotesFormatter],
              decoration: const InputDecoration(
                labelText: 'Description (Optional)',
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _pdfUrlCtrl,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'PDF Reference URL (Optional)',
                hintText: 'https://example.com/catalog.pdf',
                prefixIcon: Icon(Icons.picture_as_pdf_outlined),
              ),
              validator: validateOptionalHttpUrl,
            ),
            if (context.watch<AuthBloc>().state.isRewardProgramAllowed) ...[
              const SizedBox(height: 12),
              TextFormField(
                controller: _rewardPointsCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'Carpenter Reward Points',
                  hintText: '0',
                  prefixIcon: Icon(Icons.stars_outlined),
                  helperText:
                      'Default points earned by a carpenter per QR scan',
                ),
              ),
            ],
            if (_isEditing) ...[
              const SizedBox(height: 12),
              SwitchListTile(
                title: const Text('Active in Catalog'),
                subtitle: const Text('Inactive products cannot be ordered'),
                value: _isActive,
                onChanged: (v) => setState(() => _isActive = v),
              ),
            ],
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(_isEditing ? 'Save Changes' : 'Create Product'),
            ),
          ],
        ),
      ),
    );
  }
}
