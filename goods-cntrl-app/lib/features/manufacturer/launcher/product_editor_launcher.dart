import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../domain/models/product.dart';

class ProductEditorArgs extends Equatable {
  const ProductEditorArgs({
    required this.manufacturerBusinessId,
    this.existingProduct,
  });

  final String manufacturerBusinessId;
  final Product? existingProduct;

  @override
  List<Object?> get props => [manufacturerBusinessId, existingProduct];
}

class ProductEditorResult extends Equatable {
  const ProductEditorResult({required this.saved, this.product});

  final bool saved;
  final Product? product;

  @override
  List<Object?> get props => [saved, product];
}

class ProductEditorLauncher {
  static const routePath = '/manufacturer/product-editor';

  Future<ProductEditorResult?> launch(
    BuildContext context,
    ProductEditorArgs args,
  ) {
    return context.push<ProductEditorResult>(routePath, extra: args);
  }
}
