import 'package:flutter/material.dart';

import '../../../core/utils/external_launcher.dart';
import '../../../domain/models/product.dart';

class ProductDetailArgs {
  const ProductDetailArgs({
    required this.product,
    this.showOrderAction = false,
  });

  final Product product;
  final bool showOrderAction;
}

class ProductDetailPage extends StatelessWidget {
  const ProductDetailPage({super.key, required this.args});

  static const routePath = '/products/detail';

  final ProductDetailArgs args;

  @override
  Widget build(BuildContext context) {
    final product = args.product;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final hasSku = product.sku != null && product.sku!.trim().isNotEmpty;
    final hasFinishing = product.finishingCode != null &&
        product.finishingCode!.trim().isNotEmpty;
    final hasDimension =
        product.dimension != null && product.dimension!.trim().isNotEmpty;
    final hasThickness =
        product.thickness != null && product.thickness!.trim().isNotEmpty;
    final hasDescription =
        product.description != null && product.description!.trim().isNotEmpty;

    final specRows = <({IconData icon, String label, String value})>[
      if (hasSku)
        (
          icon: Icons.tag_outlined,
          label: 'Product Code',
          value: product.sku!.trim(),
        ),
      if (hasFinishing)
        (
          icon: Icons.texture_outlined,
          label: 'Finishing Code',
          value: product.finishingCode!.trim(),
        ),
      if (hasDimension)
        (
          icon: Icons.straighten_outlined,
          label: 'Dimension',
          value: product.dimension!.trim(),
        ),
      if (hasThickness)
        (
          icon: Icons.layers_outlined,
          label: 'Thickness',
          value: product.thickness!.trim(),
        ),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Product Details')),
      bottomNavigationBar: args.showOrderAction
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: FilledButton.icon(
                  onPressed: () => Navigator.of(context).pop(true),
                  icon: const Icon(Icons.add_shopping_cart),
                  label: const Text('Order This Product'),
                ),
              ),
            )
          : null,
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    product.formattedDisplayName,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (product.manufacturerName != null &&
                      product.manufacturerName!.trim().isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(
                          Icons.storefront_outlined,
                          size: 18,
                          color: colorScheme.primary,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            product.manufacturerName!.trim(),
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colorScheme.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (specRows.isNotEmpty) ...[
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Specifications',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    for (var i = 0; i < specRows.length; i++) ...[
                      if (i > 0) const Divider(height: 20),
                      _SpecRow(
                        icon: specRows[i].icon,
                        label: specRows[i].label,
                        value: specRows[i].value,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
          if (hasDescription) ...[
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Description',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      product.description!.trim(),
                      style: theme.textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (product.hasPdfUrl) ...[
            const SizedBox(height: 12),
            Card(
              child: ListTile(
                leading: Icon(
                  Icons.picture_as_pdf_outlined,
                  color: colorScheme.primary,
                ),
                title: const Text(
                  'Product Catalog PDF',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: const Text('Tap to open public Google Drive PDF'),
                trailing: const Icon(Icons.open_in_new, size: 18),
                onTap: () => launchExternalUrl(context, product.pdfUrl!),
              ),
            ),
          ],
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

class _SpecRow extends StatelessWidget {
  const _SpecRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 18, color: colorScheme.onSurfaceVariant),
        ),
        const SizedBox(width: 10),
        Text(
          label,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}
