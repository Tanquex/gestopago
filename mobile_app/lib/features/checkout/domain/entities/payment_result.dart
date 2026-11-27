import 'package:equatable/equatable.dart';

class PaymentResult extends Equatable {
  final int idTransaccion;
  final String randomString;
  final String? upc;
  final String numCuenta;
  final int idServicio;
  final int idProducto;
  final String nombreServicio;
  final String nombreProducto;
  final double precio;
  final double saldoRestante;
  final String telefonoReferencia;
  final String estatus;
  final String? codigoProveedor;
  final String? mensajeProveedor;
  final String? folioProveedor;
  final String? autorizacionProveedor;
  final String? pinDigital;
  final String? leyendaCanje;
  final DateTime? fechaTransaccion;

  const PaymentResult({
    required this.idTransaccion,
    required this.randomString,
    this.upc,
    required this.numCuenta,
    required this.idServicio,
    required this.idProducto,
    required this.nombreServicio,
    required this.nombreProducto,
    required this.precio,
    required this.saldoRestante,
    required this.telefonoReferencia,
    required this.estatus,
    this.codigoProveedor,
    this.mensajeProveedor,
    this.folioProveedor,
    this.autorizacionProveedor,
    this.pinDigital,
    this.leyendaCanje,
    this.fechaTransaccion,
  });

  bool get isSuccess => estatus.toUpperCase() == 'EXITOSA';
  bool get isRejected => estatus.toUpperCase() == 'RECHAZADA';
  bool get isUncertain => estatus.toUpperCase() == 'EN_REVISION';

  @override
  List<Object?> get props => [idTransaccion, randomString, estatus, precio, saldoRestante];
}
