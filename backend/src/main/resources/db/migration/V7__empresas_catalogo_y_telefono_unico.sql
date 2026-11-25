-- =========================================================================
-- V7__empresas_catalogo_y_telefono_unico.sql
-- 1. Desduplica teléfonos existentes antes de aplicar restricción UNIQUE
-- 2. Crea catálogo persistente de empresas agregadas por usuarios
-- =========================================================================

WITH duplicados AS (
    SELECT id, ROW_NUMBER() OVER (PARTITION BY telefono_movil ORDER BY id) AS rn
    FROM clientes
)
UPDATE clientes c
SET telefono_movil = LPAD(RIGHT((9000000000::BIGINT + c.id)::TEXT, 10), 10, '9')
FROM duplicados d
WHERE c.id = d.id AND d.rn > 1;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint WHERE conname = 'uq_clientes_telefono_movil'
    ) THEN
        ALTER TABLE clientes ADD CONSTRAINT uq_clientes_telefono_movil UNIQUE (telefono_movil);
    END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_clientes_telefono_lookup ON clientes(telefono_movil);

CREATE TABLE IF NOT EXISTS catalogo_empresas (
    id                  BIGSERIAL PRIMARY KEY,
    nombre              VARCHAR(100) NOT NULL,
    nombre_normalizado  VARCHAR(100) NOT NULL,
    dominio             VARCHAR(120),
    origen              VARCHAR(30)  NOT NULL DEFAULT 'USUARIO',
    fecha_creacion      TIMESTAMP    NOT NULL DEFAULT NOW(),
    CONSTRAINT uq_catalogo_empresas_norm UNIQUE (nombre_normalizado)
);

CREATE INDEX IF NOT EXISTS idx_catalogo_empresas_nombre ON catalogo_empresas(nombre_normalizado);
