-- MIGRACIÓN V10: Ampliar columna upc para almacenar literalmente el UPC real devuelto por GestoPago
ALTER TABLE transacciones_servicio ALTER COLUMN upc TYPE VARCHAR(64);
