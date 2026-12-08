-- B3 — Ejecutar manualmente en Supabase > SQL Editor (base PuntoDeVenta).
-- Migración aditiva: no borra datos ni modifica movimientos de inventario o ventas.
BEGIN;
CREATE TABLE IF NOT EXISTS public.proveedores_catalogo_pg (
  id BIGSERIAL PRIMARY KEY,
  mongo_id VARCHAR(24) NOT NULL UNIQUE,
  nombre VARCHAR(200) NOT NULL,
  contacto VARCHAR(200) NOT NULL DEFAULT '',
  telefono VARCHAR(60) NOT NULL DEFAULT '',
  correo VARCHAR(254) NOT NULL DEFAULT '',
  actualizado_en TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CONSTRAINT chk_b3_mongo_id CHECK (mongo_id ~ '^[0-9a-fA-F]{24}$')
);
ALTER TABLE public.productos
  ADD COLUMN IF NOT EXISTS fecha_caducidad DATE,
  ADD COLUMN IF NOT EXISTS susceptible_merma BOOLEAN NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS proveedor_catalogo_id BIGINT REFERENCES public.proveedores_catalogo_pg(id);
CREATE INDEX IF NOT EXISTS idx_b3_productos_caducidad
  ON public.productos(fecha_caducidad)
  WHERE activo = TRUE AND fecha_caducidad IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_b3_productos_proveedor
  ON public.productos(proveedor_catalogo_id)
  WHERE proveedor_catalogo_id IS NOT NULL;
COMMIT;
-- Prueba de lectura opcional:
-- SELECT id,nombre,fecha_caducidad,proveedor_catalogo_id,susceptible_merma FROM productos LIMIT 5;
