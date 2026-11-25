-- MIGRACIÓN V6: Ajustar longitudes reales de nombres y apellidos de clientes a 52 caracteres
ALTER TABLE clientes ALTER COLUMN nombre TYPE VARCHAR(52);
ALTER TABLE clientes ALTER COLUMN segundo_nombre TYPE VARCHAR(52);
ALTER TABLE clientes ALTER COLUMN apellido_paterno TYPE VARCHAR(52);
ALTER TABLE clientes ALTER COLUMN apellido_materno TYPE VARCHAR(52);
