-- MIGRACIÓN V11: Permitir numero_exterior opcional en domicilios (ej. domicilios sin número / S/N)
ALTER TABLE domicilios ALTER COLUMN numero_exterior DROP NOT NULL;
