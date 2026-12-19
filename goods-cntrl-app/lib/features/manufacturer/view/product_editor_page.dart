import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/injection.dart';
import '../../../core/errors/failures.dart';
import '../../../core/utils/external_launcher.dart';
import '../../../core/utils/text_input_rules.dart';
import '../../../data/repositories/product_repository.dart';
import '../../../domain/models/product.dart';
import '../../auth/bloc/auth_bloc.dart';
import '../launcher/product_editor_launcher.dart';

class ProductEditorPage extends StatefulWidget {
  const ProductEditorPage({super.key, required this.args});

  final ProductEditorArgs args;

  @override
  State<ProductEditorPage> createState() => _ProductEditorPageState();
}

class _ProductEditorPageState extends State<ProductEditorPage> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _skuCtrl = TextEditingController();
  final _finishingCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _pdfUrlCtrl = TextEditingController();
  final _rewardPointsCtrl = TextEditingController();

  String _selectedDimension = Product.fixedDimension;
  String? _selectedThickness;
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
      _finishingCtrl.text = existing.finishingCode ?? '';
      _selectedDimension = Product.fixedDimension;
      final existingThick = existing.thickness?.trim();
      if (existingThick != null &&
          Product.allowedThicknesses.contains(existingThick)) {
        _selectedThickness = existingThick;
      } else {
        _selectedThickness = Product.allowedThicknesses.first;
      }
      _descCtrl.text = existing.description ?? '';
      _pdfUrlCtrl.text = existing.pdfUrl ?? '';
      _rewardPointsCtrl.text = existing.rewardPoints.toString();
      _isActive = existing.isActive;
    } else {
      _selectedDimension = Product.fixedDimension;
      _selectedThickness = Product.allowedThicknesses.first;
      _rewardPointsCtrl.text = '0';
    }
    _nameCtrl.addListener(_onPreviewChanged);
    _skuCtrl.addListener(_onPreviewChanged);
    _finishingCtrl.addListener(_onPreviewChanged);
  }

  void _onPreviewChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _nameCtrl.removeListener(_onPreviewChanged);
    _skuCtrl.removeListener(_onPreviewChanged);
    _finishingCtrl.removeListener(_onPreviewChanged);
    _nameCtrl.dispose();
    _skuCtrl.dispose();
    _finishingCtrl.dispose();
    _descCtrl.dispose();
    _pdfUrlCtrl.dispose();
    _rewardPointsCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedThickness == null ||
        !Product.allowedThicknesses.contains(_selectedThickness)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select product thickness.')),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final rewardPts = int.tryParse(_rewardPointsCtrl.text.trim()) ?? 0;
      final product = _isEditing
          ? await _productRepo.updateProduct(
              productId: widget.args.existingProduct!.id,
              name: _nameCtrl.text.trim(),
              sku: _skuCtrl.text.trim(),
              finishingCode: _finishingCtrl.text.trim(),
              dimension: _selectedDimension,
              thickness: _selectedThickness!,
              description: _descCtrl.text.trim(),
              pdfUrl: _pdfUrlCtrl.text.trim(),
              rewardPoints: rewardPts,
              isActive: _isActive,
            )
          : await _productRepo.createProduct(
              manufacturerBusinessId: widget.args.manufacturerBusinessId,
              name: _nameCtrl.text.trim(),
              sku: _skuCtrl.text.trim(),
              finishingCode: _finishingCtrl.text.trim(),
              dimension: _selectedDimension,
              thickness: _selectedThickness!,
              description: _descCtrl.text.trim(),
              pdfUrl: _pdfUrlCtrl.text.trim(),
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
    final previewTitle = Product.formatDisplayTitle(
      name: _nameCtrl.text,
      productCode: _skuCtrl.text,
      finishingCode: _finishingCtrl.text,
      dimension: _selectedDimension,
      thickness: _selectedThickness,
    );

    return Scaffold(
      appBar: AppBar(title: Text(_isEditing ? 'Edit Product' : 'Add Product')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Card(
              elevation: 0,
              color: theme.colorScheme.primaryContainer.withValues(alpha: 0.45),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Catalog Display Preview',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      previewTitle,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _nameCtrl,
              textCapitalization: TextCapitalization.words,
              inputFormatters: [TextInputRules.businessOrProductNameFormatter],
              decoration: const InputDecoration(
                labelText: 'Product Name *',
                hintText: 'e.g. Royal Teak',
              ),
              validator: (v) => (v == null || v.trim().isEmpty)
                  ? 'Product name is required'
                  : null,
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _skuCtrl,
                    textCapitalization: TextCapitalization.characters,
                    inputFormatters: [TextInputRules.codeFormatter],
                    decoration: const InputDecoration(
                      labelText: 'Product Code *',
                      hintText: 'e.g. 1012',
                    ),
                    validator: (v) => TextInputRules.validate(
                      v,
                      allowedPattern: TextInputRules.codeAllowed,
                      fieldName: 'Product code',
                      required: true,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _finishingCtrl,
                    textCapitalization: TextCapitalization.characters,
                    inputFormatters: [TextInputRules.codeFormatter],
                    decoration: const InputDecoration(
                      labelText: 'Finishing Code *',
                      hintText: 'e.g. SF, HG, Matt',
                    ),
                    validator: (v) => TextInputRules.validate(
                      v,
                      allowedPattern: TextInputRules.codeAllowed,
                      fieldName: 'Finishing code',
                      required: true,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Card(
              elevation: 0,
              color: theme.colorScheme.surfaceContainerLow,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(
                  color:
                      theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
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
                          'Laminate Specifications *',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Dimension *',
                      style: theme.textTheme.labelLarge,
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final dim in Product.allowedDimensions)
                          ChoiceChip(
                            label: Text(dim),
                            selected: _selectedDimension == dim,
                            onSelected: (_) =>
                                setState(() => _selectedDimension = dim),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Thickness *',
                      style: theme.textTheme.labelLarge,
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final thick in Product.allowedThicknesses)
                          ChoiceChip(
                            label: Text(thick),
                            selected: _selectedThickness == thick,
                            onSelected: (_) =>
                                setState(() => _selectedThickness = thick),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _pdfUrlCtrl,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Public Google Drive PDF Link *',
                hintText: 'https://drive.google.com/file/d/.../view',
                helperText:
                    "Paste public 'Anyone with the link' Google Drive PDF URL",
                prefixIcon: Icon(Icons.picture_as_pdf_outlined),
              ),
              validator: validateRequiredPublicPdfUrl,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _descCtrl,
              maxLines: 3,
              inputFormatters: [TextInputRules.addressOrNotesFormatter],
              decoration: const InputDecoration(
                labelText: 'Description (Optional)',
              ),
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
