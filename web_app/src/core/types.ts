export interface UserSession {
  token: string;
  correo: string;
  clienteId?: number;
  nombreCliente: string;
  numCuenta: string;
  saldoDisponible: number;
  sessionId: string;
  faceIdEnabled: boolean;
  webFaceIdEnabled?: boolean;
  mobileBiometricEnabled?: boolean;
}

export interface PreAuthChallenge {
  preAuthToken: string;
  correo: string;
  totpSecret?: string;
  otpauthUri?: string;
  demoCurrentOtpHint?: string;
  faceIdEnabled: boolean;
  webFaceIdEnabled?: boolean;
  mobileBiometricEnabled?: boolean;
}

export interface RegisterResponse {
  clienteId: number;
  correo: string;
  nombreCompleto: string;
  numCuenta: string;
  saldoDisponible: number;
  totpSecret: string;
  otpauthUri: string;
  mensaje: string;
}

export interface ProductItem {
  idProducto: number;
  idServicio: number;
  servicio: string;
  producto: string;
  idCatTipoServicio?: number;
  categoria: string;
  tipoFront: number;
  precio: number;
  tipoReferencia?: string;
  legend?: string;
  logoUrl?: string;
  referenciaImagenUrl?: string;
}

export interface PaymentResult {
  idTransaccion: number;
  randomString: string;
  upc?: string;
  numCuenta: string;
  idServicio: number;
  idProducto: number;
  nombreServicio: string;
  nombreProducto: string;
  precio: number;
  saldoRestante: number;
  telefonoReferencia: string;
  estatus: 'EXITOSA' | 'RECHAZADA' | 'EN_REVISION' | 'PENDIENTE';
  codigoProveedor?: string;
  mensajeProveedor?: string;
  folioProveedor?: string;
  autorizacionProveedor?: string;
  pinDigital?: string;
  leyendaCanje?: string;
  fechaTransaccion?: string;
}
