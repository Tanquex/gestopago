-- MIGRACIÓN V8: Agregar código UPC numérico de 10 dígitos a transacciones_servicio
ALTER TABLE transacciones_servicio ADD COLUMN IF NOT EXISTS upc VARCHAR(10);

UPDATE transacciones_servicio
SET upc = LPAD(RIGHT((1000000000::BIGINT + id * 7919)::TEXT, 10), 10, '0')
WHERE upc IS NULL OR LENGTH(TRIM(upc)) <> 10;

CREATE INDEX IF NOT EXISTS idx_transacciones_upc ON transacciones_servicio(upc);
