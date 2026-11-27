import '../entities/payment_result.dart';

abstract class CheckoutRepository {
  Future<PaymentResult> processPayment({
    required String numCuenta,
    required int idServicio,
    required int idProducto,
    required double precio,
    required String telefonoReferencia,
    required String bandera,
    required String randomString,
    String? pin,
    String? codigoOtp,
    String? faceIdProof,
  });

  Future<PaymentResult> confirmTransaction(int idTransaccion);

  Future<Map<String, dynamic>> sendReceiptEmail(int idTransaccion);

  Future<Map<String, dynamic>> verifyReference({
    required int idServicio,
    required int idProducto,
    required String referencia,
  });
}
