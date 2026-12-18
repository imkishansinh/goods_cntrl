import 'package:equatable/equatable.dart';

class Product extends Equatable {
  const Product({
    required this.id,
    required this.manufacturerBusinessId,
    required this.name,
    this.description,
    this.sku,
    this.unit,
    this.dimension,
    this.thickness,
    this.pdfUrl,
    this.rewardPoints = 0,
    this.isActive = true,
    this.manufacturerName,
    this.createdAt,
  });

  final String id;
  final String manufacturerBusinessId;
  final String name;
  final String? description;
  final String? sku;
  final String? unit;
  final String? dimension;
  final String? thickness;
  final String? pdfUrl;
  final int rewardPoints;
  final bool isActive;
  final String? manufacturerName;
  final DateTime? createdAt;

  bool get hasPdfUrl => pdfUrl != null && pdfUrl!.trim().isNotEmpty;

  factory Product.fromJson(Map<String, dynamic> json) {
    final businessMap = json['businesses'] as Map<String, dynamic>?;
    return Product(
      id: json['id'] as String,
      manufacturerBusinessId: json['manufacturer_business_id'] as String,
      name: json['name'] as String? ?? '',
      description: json['description'] as String?,
      sku: json['sku'] as String?,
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
