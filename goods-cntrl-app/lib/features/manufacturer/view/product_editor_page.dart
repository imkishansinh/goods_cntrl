import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/injection.dart';
import '../../../core/errors/failures.dart';
import '../../../core/utils/external_launcher.dart';
import '../../../data/repositories/product_repository.dart';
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
  final _unitCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _pdfUrlCtrl = TextEditingController();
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
      _descCtrl.text = existing.description ?? '';
      _pdfUrlCtrl.text = existing.pdfUrl ?? '';
      _isActive = existing.isActive;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _skuCtrl.dispose();
    _unitCtrl.dispose();
    _descCtrl.dispose();
    _pdfUrlCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final product = _isEditing
          ? await _productRepo.updateProduct(
              productId: widget.args.existingProduct!.id,
              name: _nameCtrl.text,
              sku: _skuCtrl.text,
              unit: _unitCtrl.text,
              description: _descCtrl.text,
              pdfUrl: _pdfUrlCtrl.text,
              isActive: _isActive,
            )
          : await _productRepo.createProduct(
              manufacturerBusinessId: widget.args.manufacturerBusinessId,
              name: _nameCtrl.text,
              sku: _skuCtrl.text,
              unit: _unitCtrl.text,
              description: _descCtrl.text,
              pdfUrl: _pdfUrlCtrl.text,
            );
      if (mounted) {
        context.pop(ProductEditorResult(saved: true, product: product));
      }
    } on AppFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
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
              decoration: const InputDecoration(
                labelText: 'Product Name *',
                hintText: 'e.g. LaminateXPremium',
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Product name is required' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _skuCtrl,
              decoration: const InputDecoration(
                labelText: 'SKU / Code (Optional)',
                hintText: 'e.g. LAM-001',
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _unitCtrl,
              decoration: const InputDecoration(
                labelText: 'Unit (Optional)',
                hintText: 'e.g. Sheet, Box, Kg',
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _descCtrl,
              maxLines: 3,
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
