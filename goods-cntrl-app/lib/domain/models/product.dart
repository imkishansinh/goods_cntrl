import 'package:equatable/equatable.dart';

class Product extends Equatable {
  const Product({
    required this.id,
    required this.manufacturerBusinessId,
    required this.name,
    this.description,
    this.sku,
    this.finishingCode,
    this.unit,
    this.dimension,
    this.thickness,
    this.pdfUrl,
    this.rewardPoints = 0,
    this.isActive = true,
    this.manufacturerName,
    this.createdAt,
  });

  static const String fixedDimension = '8×4';
  static const List<String> allowedDimensions = [fixedDimension];
  static const List<String> allowedThicknesses = ['1.25 mm', '1.5 mm'];

  final String id;
  final String manufacturerBusinessId;
  final String name;
  final String? description;

  /// Product Code (backed by `sku` column in `public.products`).
  final String? sku;

  /// Laminate surface texture / finishing code (e.g. `SF`, `HG`, `Matt`).
  final String? finishingCode;

  /// Legacy column retained for backward compatibility; removed from v2 UI.
  final String? unit;
  final String? dimension;
  final String? thickness;
  final String? pdfUrl;
  final int rewardPoints;
  final bool isActive;
  final String? manufacturerName;
  final DateTime? createdAt;

  String? get productCode => sku;

  bool get hasPdfUrl => pdfUrl != null && pdfUrl!.trim().isNotEmpty;

  /// Unified visibility rule: `Product name • Product code (Finishing code) • 8×4 • mm`.
  String get formattedDisplayName => formatDisplayTitle(
        name: name,
        productCode: sku,
        finishingCode: finishingCode,
        dimension: dimension,
        thickness: thickness,
      );

  static String formatDisplayTitle({
    required String name,
    String? productCode,
    String? finishingCode,
    String? dimension,
    String? thickness,
  }) {
    final trimmedName = name.trim().isEmpty ? 'Product' : name.trim();
    final code = productCode?.trim() ?? '';
    final finish = finishingCode?.trim() ?? '';
    final dim = dimension?.trim() ?? '';
    final thick = thickness?.trim() ?? '';

    String? codeSegment;
    if (code.isNotEmpty && finish.isNotEmpty) {
      codeSegment = '$code ($finish)';
    } else if (code.isNotEmpty) {
      codeSegment = code;
    } else if (finish.isNotEmpty) {
      codeSegment = finish;
    }

    return [
      trimmedName,
      ?codeSegment,
      if (dim.isNotEmpty) dim,
      if (thick.isNotEmpty) thick,
    ].join(' • ');
  }

  factory Product.fromJson(Map<String, dynamic> json) {
    final businessMap = json['businesses'] as Map<String, dynamic>?;
    return Product(
      id: json['id'] as String,
      manufacturerBusinessId: json['manufacturer_business_id'] as String,
      name: json['name'] as String? ?? '',
      description: json['description'] as String?,
      sku: json['sku'] as String?,
      finishingCode: json['finishing_code'] as String?,
      unit: json['unit'] as String?,
      dimension: json['dimension'] as String?,
      thickness: json['thickness'] as String?,
      pdfUrl: json['pdf_url'] as String?,
      rewardPoints: (json['reward_points'] as num?)?.toInt() ?? 0,
      isActive: json['is_active'] as bool? ?? true,
      manufacturerName: businessMap?['business_name'] as String?,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'] as String)
          : null,
    );
  }

  @override
  List<Object?> get props => [
        id,
        manufacturerBusinessId,
        name,
        description,
        sku,
        finishingCode,
        unit,
        dimension,
        thickness,
        pdfUrl,
        rewardPoints,
        isActive,
        manufacturerName,
        createdAt,
      ];
}
