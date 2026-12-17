-- Bonos regalo: códigos únicos sincronizados en el VPS.

CREATE TABLE IF NOT EXISTS bono_regalo (
  id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  codigo TEXT NOT NULL,
  contenido TEXT NOT NULL,
  canjeado BOOLEAN NOT NULL DEFAULT false,
  creado_en TIMESTAMPTZ NOT NULL DEFAULT now(),
  canjeado_en TIMESTAMPTZ,
  notas_canje TEXT,
  CONSTRAINT bono_regalo_codigo_unique UNIQUE (codigo)
);

CREATE INDEX IF NOT EXISTS bono_regalo_canjeado_idx
  ON bono_regalo (canjeado);

CREATE INDEX IF NOT EXISTS bono_regalo_creado_en_idx
  ON bono_regalo (creado_en DESC);
