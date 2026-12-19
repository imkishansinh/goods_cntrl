import '../../core/pagination/paginated_result.dart';
import '../../domain/models/product.dart';
import '../services/supabase_product_service.dart';

class ProductRepository {
  ProductRepository(this._service);

  final SupabaseProductService _service;

  Future<PaginatedResult<Product>> getProductsPage({
    String? manufacturerBusinessId,
    bool activeOnly = false,
    String? searchQuery,
    int page = 0,
    int pageSize = PaginatedResult.defaultPageSize,
  }) async {
    final rows = await _service.fetchProducts(
      manufacturerBusinessId: manufacturerBusinessId,
      activeOnly: activeOnly,
      searchQuery: searchQuery,
      page: page,
      pageSize: pageSize,
    );
    return PaginatedResult.fromFetchedRows(
      rows.map(Product.fromJson).toList(),
      page: page,
      pageSize: pageSize,
    );
  }

  Future<List<Product>> getProducts({
    String? manufacturerBusinessId,
    bool activeOnly = false,
  }) async {
    final res = await getProductsPage(
      manufacturerBusinessId: manufacturerBusinessId,
      activeOnly: activeOnly,
      page: 0,
      pageSize: 100,
    );
    return res.items;
  }

  Future<Product> createProduct({
    required String manufacturerBusinessId,
    required String name,
    required String sku,
    required String finishingCode,
    required String dimension,
    required String thickness,
    required String pdfUrl,
    String? description,
    int rewardPoints = 0,
  }) async {
    final json = await _service.createProduct(
      manufacturerBusinessId: manufacturerBusinessId,
      name: name,
      sku: sku,
      finishingCode: finishingCode,
      dimension: dimension,
      thickness: thickness,
      pdfUrl: pdfUrl,
      description: description,
      rewardPoints: rewardPoints,
    );
    return Product.fromJson(json);
  }

  Future<Product> updateProduct({
    required String productId,
    required String name,
    required String sku,
    required String finishingCode,
    required String dimension,
    required String thickness,
    required String pdfUrl,
    String? description,
    int? rewardPoints,
    required bool isActive,
  }) async {
    final json = await _service.updateProduct(
      productId: productId,
      name: name,
      sku: sku,
      finishingCode: finishingCode,
      dimension: dimension,
      thickness: thickness,
      pdfUrl: pdfUrl,
      description: description,
      rewardPoints: rewardPoints,
      isActive: isActive,
    );
    return Product.fromJson(json);
  }
}
