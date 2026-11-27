import 'package:flutter_test/flutter_test.dart';
import 'package:gestopago_mobile/core/error/exceptions.dart';
import 'package:gestopago_mobile/features/catalog/data/models/product_model.dart';
import 'package:gestopago_mobile/features/catalog/domain/repositories/catalog_repository.dart';
import 'package:gestopago_mobile/features/catalog/presentation/cubit/catalog_cubit.dart';
import 'package:gestopago_mobile/features/checkout/domain/entities/payment_result.dart';
import 'package:gestopago_mobile/features/checkout/domain/repositories/checkout_repository.dart';
import 'package:gestopago_mobile/features/checkout/presentation/cubit/checkout_cubit.dart';
import 'package:mocktail/mocktail.dart';

class MockCatalogRepository extends Mock implements CatalogRepository {}
class MockCheckoutRepository extends Mock implements CheckoutRepository {}

void main() {
  group('CatalogCubit y ProductModel', () {
    test('ProductModel deserializa logos y categoría oficial de PuntoRed', () {
      final model = ProductModel.fromJson(const {
        'idProducto': 582,
        'idServicio': 133,
        'servicio': 'Telcel',
        'producto': 'Recarga Telcel \$100',
        'idCatTipoServicio': 2,
        'categoria': 'Telcel',
        'tipoFront': 1,
        'precio': 100.0,
        'logoUrl': 'https://gestopago.portalventas.net/sistema/images/gestopago/servicios/133.png',
      });

      expect(model.idProducto, 582);
      expect(model.isServicePayment, isFalse);
      expect(model.logoUrl, contains('133.png'));
    });

    test('CatalogCubit carga catálogo paginado correctamente', () async {
      final repo = MockCatalogRepository();
      when(() => repo.getProducts(
            page: 0,
            size: 12,
            idCatTipoServicio: null,
            search: '',
            forceRefresh: false,
          )).thenAnswer((_) async => const PaginatedCatalog(
            items: [],
            page: 0,
            totalPages: 1,
            totalElements: 0,
          ));

      final cubit = CatalogCubit(repository: repo);
      await cubit.loadProducts();
      expect(cubit.state, isA<CatalogLoaded>());
    });
  });

  group('CheckoutCubit - Anti doble clic y manejo de timeout', () {
    test('ignora un segundo clic simultáneo mientras una compra está en curso', () async {
      final repo = MockCheckoutRepository();
      when(() => repo.processPayment(
            numCuenta: any(named: 'numCuenta'),
            idServicio: any(named: 'idServicio'),
            idProducto: any(named: 'idProducto'),
            precio: any(named: 'precio'),
            telefonoReferencia: any(named: 'telefonoReferencia'),
            bandera: any(named: 'bandera'),
            randomString: any(named: 'randomString'),
            pin: any(named: 'pin'),
            codigoOtp: any(named: 'codigoOtp'),
            faceIdProof: any(named: 'faceIdProof'),
          )).thenAnswer((_) async {
        await Future.delayed(const Duration(milliseconds: 80));
        return const PaymentResult(
          idTransaccion: 1,
          randomString: 'GP-123',
          numCuenta: '4152********2222',
          idServicio: 133,
          idProducto: 582,
          nombreServicio: 'Telcel',
          nombreProducto: 'Recarga Telcel \$100',
          precio: 100.0,
          saldoRestante: 14900.0,
          telefonoReferencia: '55******78',
          estatus: 'EXITOSA',
        );
      });

      final cubit = CheckoutCubit(repository: repo);

      final f1 = cubit.executePurchase(
        numCuenta: '4152000011112222',
        idServicio: 133,
        idProducto: 582,
        precio: 100.0,
        telefonoReferencia: '5512345678',
        bandera: 'SIN_REFERENCIA',
        codigoOtp: '123456',
      );
      final f2 = cubit.executePurchase(
        numCuenta: '4152000011112222',
        idServicio: 133,
        idProducto: 582,
        precio: 100.0,
        telefonoReferencia: '5512345678',
        bandera: 'SIN_REFERENCIA',
        codigoOtp: '123456',
      );

      await Future.wait([f1, f2]);

      verify(() => repo.processPayment(
            numCuenta: any(named: 'numCuenta'),
            idServicio: any(named: 'idServicio'),
            idProducto: any(named: 'idProducto'),
            precio: any(named: 'precio'),
            telefonoReferencia: any(named: 'telefonoReferencia'),
            bandera: any(named: 'bandera'),
            randomString: any(named: 'randomString'),
            pin: any(named: 'pin'),
            codigoOtp: any(named: 'codigoOtp'),
            faceIdProof: any(named: 'faceIdProof'),
          )).called(1);
      expect(cubit.state, isA<CheckoutSuccess>());
    });

    test('un timeout pasa a CheckoutUncertain para conciliar con confirmTx sin reintentar ciegamente', () async {
      final repo = MockCheckoutRepository();
      when(() => repo.processPayment(
            numCuenta: any(named: 'numCuenta'),
            idServicio: any(named: 'idServicio'),
            idProducto: any(named: 'idProducto'),
            precio: any(named: 'precio'),
            telefonoReferencia: any(named: 'telefonoReferencia'),
            bandera: any(named: 'bandera'),
            randomString: any(named: 'randomString'),
            pin: any(named: 'pin'),
            codigoOtp: any(named: 'codigoOtp'),
            faceIdProof: any(named: 'faceIdProof'),
          )).thenThrow(const UncertainTransactionException(message: 'Timeout 504'));

      final cubit = CheckoutCubit(repository: repo);
      await cubit.executePurchase(
        numCuenta: '4152000011112222',
        idServicio: 133,
        idProducto: 582,
        precio: 100.0,
        telefonoReferencia: '5512345678',
        bandera: 'SIN_REFERENCIA',
        codigoOtp: '123456',
      );

      expect(cubit.state, isA<CheckoutUncertain>());
    });

    test('un rechazo con autorizacion -1 pasa a CheckoutRejected para generar ticket rechazado', () async {
      final repo = MockCheckoutRepository();
      when(() => repo.processPayment(
            numCuenta: any(named: 'numCuenta'),
            idServicio: any(named: 'idServicio'),
            idProducto: any(named: 'idProducto'),
            precio: any(named: 'precio'),
            telefonoReferencia: any(named: 'telefonoReferencia'),
            bandera: any(named: 'bandera'),
            randomString: any(named: 'randomString'),
            pin: any(named: 'pin'),
            codigoOtp: any(named: 'codigoOtp'),
            faceIdProof: any(named: 'faceIdProof'),
          )).thenAnswer((_) async => const PaymentResult(
            idTransaccion: 99,
            randomString: 'GP-RECHAZO-1',
            numCuenta: '4152********2222',
            idServicio: 133,
            idProducto: 582,
            nombreServicio: 'Telcel',
            nombreProducto: 'Recarga Telcel \$100',
            precio: 100.0,
            saldoRestante: 15000.0,
            telefonoReferencia: '11******11',
            estatus: 'RECHAZADA',
            codigoProveedor: '55',
            mensajeProveedor: 'IP no autorizada',
            autorizacionProveedor: '-1',
          ));

      final cubit = CheckoutCubit(repository: repo);
      await cubit.executePurchase(
        numCuenta: '4152000011112222',
        idServicio: 133,
        idProducto: 582,
        precio: 100.0,
        telefonoReferencia: '1111111111',
        bandera: 'SIN_REFERENCIA',
        codigoOtp: '123456',
      );

      expect(cubit.state, isA<CheckoutRejected>());
      final state = cubit.state as CheckoutRejected;
      expect(state.result.autorizacionProveedor, '-1');
      expect(state.result.isRejected, isTrue);
    });
  });
}
