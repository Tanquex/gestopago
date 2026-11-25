import '../../domain/entities/payment_result.dart';

class PaymentResultModel extends PaymentResult {
  const PaymentResultModel({
    required super.idTransaccion,
    required super.randomString,
    super.upc,
    required super.numCuenta,
    required super.idServicio,
    required super.idProducto,
    required super.nombreServicio,
    required super.nombreProducto,
    required super.precio,
    required super.saldoRestante,
    required super.telefonoReferencia,
    required super.estatus,
    super.codigoProveedor,
    super.mensajeProveedor,
    super.folioProveedor,
    super.autorizacionProveedor,
    super.pinDigital,
    super.leyendaCanje,
    super.fechaTransaccion,
  });

  factory PaymentResultModel.fromJson(Map<String, dynamic> json) {
    return PaymentResultModel(
      idTransaccion: (json['idTransaccion'] as num?)?.toInt() ?? 0,
      randomString: json['randomString']?.toString() ?? '',
      upc: json['upc']?.toString(),
      numCuenta: json['numCuenta']?.toString() ?? '',
      idServicio: (json['idServicio'] as num?)?.toInt() ?? 0,
      idProducto: (json['idProducto'] as num?)?.toInt() ?? 0,
      nombreServicio: json['nombreServicio']?.toString() ?? 'Servicio',
      nombreProducto: json['nombreProducto']?.toString() ?? 'Producto',
      precio: (json['precio'] as num?)?.toDouble() ?? 0.0,
      saldoRestante: (json['saldoRestante'] as num?)?.toDouble() ?? 0.0,
      telefonoReferencia: json['telefonoReferencia']?.toString() ?? '',
      estatus: json['estatus']?.toString() ?? 'PENDIENTE',
      codigoProveedor: json['codigoProveedor']?.toString(),
      mensajeProveedor: json['mensajeProveedor']?.toString(),
      folioProveedor: json['folioProveedor']?.toString(),
      autorizacionProveedor: json['autorizacionProveedor']?.toString(),
      pinDigital: json['pinDigital']?.toString(),
      leyendaCanje: json['leyendaCanje']?.toString(),
      fechaTransaccion: json['fechaTransaccion'] != null
          ? DateTime.tryParse(json['fechaTransaccion'].toString())
          : null,
    );
  }
}
