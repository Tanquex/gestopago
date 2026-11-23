import 'package:equatable/equatable.dart';

class Product extends Equatable {
  final int idProducto;
  final int idServicio;
  final String servicio;
  final String producto;
  final int? idCatTipoServicio;
  final String categoria;
  final int tipoFront;
  final double precio;
  final String? tipoReferencia;
  final String? legend;
  final String? logoUrl;
  final String? referenciaImagenUrl;

  const Product({
    required this.idProducto,
    required this.idServicio,
    required this.servicio,
    required this.producto,
    this.idCatTipoServicio,
    required this.categoria,
    required this.tipoFront,
    required this.precio,
    this.tipoReferencia,
    this.legend,
    this.logoUrl,
    this.referenciaImagenUrl,
  });

  bool get isServicePayment => tipoFront == 2;
  bool get isGiftPin => idCatTipoServicio == 10 || idCatTipoServicio == 11;

  @override
  List<Object?> get props => [idProducto, idServicio, servicio, producto, precio, tipoFront];
}
