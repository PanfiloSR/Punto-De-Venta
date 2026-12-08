-- Esquema de auditoría del agente de seguridad (PostgreSQL / Supabase).
-- Ejecutar una vez en el SQL Editor de Supabase.

CREATE SCHEMA IF NOT EXISTS auditoria;

CREATE TABLE IF NOT EXISTS auditoria.eventos (
  id            BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  tipo          TEXT        NOT NULL,   -- login_ok | login_fail | token_invalido | db_query
  usuario       TEXT,
  rol           TEXT,
  ip            TEXT,
  pais          TEXT,
  user_agent    TEXT,
  detalle       TEXT,
  fecha         TIMESTAMPTZ NOT NULL,
  registrado_en TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS auditoria.alertas (
  id            BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  regla         TEXT        NOT NULL,
  severidad     TEXT        NOT NULL,   -- baja | media | alta | critica
  mensaje       TEXT        NOT NULL,
  analisis      TEXT,                   -- explicación generada por Groq (puede ser NULL)
  usuario       TEXT,
  ip            TEXT,
  contexto      JSONB       NOT NULL DEFAULT '{}'::jsonb,
  notificada    BOOLEAN     NOT NULL DEFAULT false,
  fecha         TIMESTAMPTZ NOT NULL,
  registrado_en TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_eventos_tipo_fecha ON auditoria.eventos (tipo, fecha DESC);
CREATE INDEX IF NOT EXISTS idx_eventos_ip_fecha   ON auditoria.eventos (ip, fecha DESC);
CREATE INDEX IF NOT EXISTS idx_alertas_fecha      ON auditoria.alertas (fecha DESC);
CREATE INDEX IF NOT EXISTS idx_alertas_severidad  ON auditoria.alertas (severidad, fecha DESC);

-- Defensa en profundidad: sin políticas, los roles anon/authenticated no leen nada.
-- (El rol con el que se conecta FastAPI, normalmente postgres, ignora RLS.)
ALTER TABLE auditoria.eventos ENABLE ROW LEVEL SECURITY;
ALTER TABLE auditoria.alertas ENABLE ROW LEVEL SECURITY;

-- OPCIONAL (equivalente a 'agente_audit' del proyecto en Go): usuario dedicado.
-- Solo INSERT sobre eventos; INSERT/UPDATE/SELECT sobre alertas. Si lo usas, el agente
-- necesitará credenciales propias en lugar de las de conectar().
-- CREATE ROLE agente_audit LOGIN PASSWORD '<contraseña-larga-y-aleatoria>';
-- GRANT USAGE ON SCHEMA auditoria TO agente_audit;
-- GRANT INSERT ON auditoria.eventos TO agente_audit;
-- GRANT SELECT, INSERT, UPDATE ON auditoria.alertas TO agente_audit;
-- GRANT USAGE ON ALL SEQUENCES IN SCHEMA auditoria TO agente_audit;
