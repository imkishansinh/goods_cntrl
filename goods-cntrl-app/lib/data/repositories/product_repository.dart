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
    String? description,
    String? sku,
    String? unit,
    String? dimension,
    String? thickness,
    String? pdfUrl,
    int rewardPoints = 0,
  }) async {
    final json = await _service.createProduct(
      manufacturerBusinessId: manufacturerBusinessId,
      name: name,
      description: description,
      sku: sku,
      unit: unit,
      dimension: dimension,
      thickness: thickness,
      pdfUrl: pdfUrl,
      rewardPoints: rewardPoints,
    );
    return Product.fromJson(json);
  }

  Future<Product> updateProduct({
    required String productId,
    required String name,
    String? description,
    String? sku,
    String? unit,
    String? dimension,
    String? thickness,
    String? pdfUrl,
    int? rewardPoints,
    required bool isActive,
  }) async {
    final json = await _service.updateProduct(
      productId: productId,
      name: name,
      description: description,
      sku: sku,
      unit: unit,
      dimension: dimension,
      thickness: thickness,
      pdfUrl: pdfUrl,
      rewardPoints: rewardPoints,
      isActive: isActive,
    );
    return Product.fromJson(json);
  }
}
