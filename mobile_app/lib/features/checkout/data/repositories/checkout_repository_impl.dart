import 'package:dio/dio.dart';
import '../../../../core/network/dio_client.dart';
import '../../../../core/security/in_code_crypto.dart';
import '../../domain/entities/payment_result.dart';
import '../../domain/repositories/checkout_repository.dart';
import '../models/payment_result_model.dart';

class CheckoutRepositoryImpl implements CheckoutRepository {
  final DioClient _client;

  CheckoutRepositoryImpl({required DioClient client}) : _client = client;

  @override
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
  }) async {
    try {
      final encryptedPayload = InCodeCrypto.encryptWithAntiReplay({
        'numCuenta': numCuenta,
        'idServicio': idServicio,
        'idProducto': idProducto,
        'precio': precio,
        'telefonoReferencia': telefonoReferencia.trim(),
        'bandera': bandera,
        if (pin != null && pin.isNotEmpty) 'pin': pin,
        if (codigoOtp != null && codigoOtp.isNotEmpty) 'codigoOtp': codigoOtp,
        if (faceIdProof != null && faceIdProof.isNotEmpty) 'faceIdProof': faceIdProof,
        'randomString': randomString,
      });

      final response = await _client.dio.post('/pagos/transaccion', data: {
        'numCuenta': numCuenta,
        'idServicio': idServicio,
        'idProducto': idProducto,
        'precio': precio,
        'telefonoReferencia': telefonoReferencia.trim(),
        'bandera': bandera,
        'randomString': randomString,
        'encryptedPayload': encryptedPayload,
      });
      return PaymentResultModel.fromJson(Map<String, dynamic>.from(response.data as Map));
    } on DioException catch (e) {
      throw _client.mapDioError(e);
    }
  }

  @override
  Future<PaymentResult> confirmTransaction(int idTransaccion) async {
    try {
      final response = await _client.dio.post('/pagos/confirmar', data: {
        'idTransaccion': idTransaccion,
      });
      return PaymentResultModel.fromJson(Map<String, dynamic>.from(response.data as Map));
    } on DioException catch (e) {
      throw _client.mapDioError(e);
    }
  }

  @override
  Future<Map<String, dynamic>> sendReceiptEmail(int idTransaccion) async {
    try {
      final response = await _client.dio.post('/pagos/enviar-ticket', data: {
        'idTransaccion': idTransaccion,
      });
      return Map<String, dynamic>.from(response.data as Map);
    } on DioException catch (e) {
      throw _client.mapDioError(e);
    }
  }

  @override
  Future<Map<String, dynamic>> verifyReference({
    required int idServicio,
    required int idProducto,
    required String referencia,
  }) async {
    try {
      final response = await _client.dio.post('/pagos/verificar-referencia', data: {
        'idServicio': idServicio,
        'idProducto': idProducto,
        'referencia': referencia.trim(),
      });
      return Map<String, dynamic>.from(response.data as Map);
    } on DioException catch (e) {
      throw _client.mapDioError(e);
    }
  }
}
