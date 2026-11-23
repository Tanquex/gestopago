import '../../domain/entities/product.dart';

class ProductModel extends Product {
  const ProductModel({
    required super.idProducto,
    required super.idServicio,
    required super.servicio,
    required super.producto,
    super.idCatTipoServicio,
    required super.categoria,
    required super.tipoFront,
    required super.precio,
    super.tipoReferencia,
    super.legend,
    super.logoUrl,
    super.referenciaImagenUrl,
  });

  factory ProductModel.fromJson(Map<String, dynamic> json) {
    return ProductModel(
      idProducto: (json['idProducto'] as num?)?.toInt() ?? 0,
      idServicio: (json['idServicio'] as num?)?.toInt() ?? 0,
      servicio: json['servicio']?.toString() ?? 'Servicio',
      producto: json['producto']?.toString() ?? 'Producto',
      idCatTipoServicio: (json['idCatTipoServicio'] as num?)?.toInt(),
      categoria: json['categoria']?.toString() ?? 'General',
      tipoFront: (json['tipoFront'] as num?)?.toInt() ?? 1,
      precio: (json['precio'] as num?)?.toDouble() ?? 0.0,
      tipoReferencia: json['tipoReferencia']?.toString(),
      legend: json['legend']?.toString(),
      logoUrl: json['logoUrl']?.toString(),
      referenciaImagenUrl: json['referenciaImagenUrl']?.toString(),
    );
  }
}
