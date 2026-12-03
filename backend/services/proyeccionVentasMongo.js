'use strict';

/**
 * B2: copia de solo inserción de ventas PAGADAS desde PostgreSQL a MongoDB.
 * PostgreSQL conserva la autoridad de transacción, importe y stock.
 * Si falla Mongo, la venta PostgreSQL SIGUE válida y se reintenta automáticamente.
 */
const mongoose = require('mongoose');
const Sale = require('../models/Sale');
const A = require('./pgAdaptador');
const { documentoVentaDesdePG } = require('./ventaMongoMapper');

const SELECT = `SELECT v.id, v.request_id, v.usuario_firebase, v.cliente,
  v.origen, v.tipo_pago, v.estatus, v.total, v.creado_en, v.pagado_en,
  COALESCE(json_agg(json_build_object(
    'product_id', 'pg:' || d.producto_id::text,
    'name', COALESCE(p.nombre, 'Producto'),
    'price', d.precio_unitario,
    'quantity', d.cantidad,
    'total', d.subtotal
  )) FILTER (WHERE d.id IS NOT NULL), '[]'::json) AS items
FROM ventas_pg v
LEFT JOIN venta_detalles_pg d ON d.venta_id = v.id
LEFT JOIN productos p ON p.id = d.producto_id
WHERE v.origen = 'Venta directa' AND v.estatus = 'Pagado'
  AND v.request_id IS NOT NULL AND LENGTH(TRIM(v.request_id)) > 0`;

function exigirMongoConectado() {
  if (mongoose.connection.readyState !== 1) {
    throw new Error('MongoDB no conectado: proyección pendiente de reintento.');
  }
}

async function consultarPorRequestId(requestId) {
  const r = await A.pool.query(`${SELECT} AND v.request_id = $1 GROUP BY v.id LIMIT 1`, [requestId]);
  return r.rows[0] || null;
}

async function consultarLote(desdeId = '0', tamano = 100) {
  const r = await A.pool.query(
    `${SELECT} AND v.id > $1::bigint GROUP BY v.id ORDER BY v.id ASC LIMIT $2`,
    [desdeId, tamano]
  );
  return r.rows;
}

async function insertarSiFalta(fila) {
  exigirMongoConectado();
  const documento = documentoVentaDesdePG(fila);
  // Operación idempotente, nunca UPDATE sobre una venta histórica existente.
  const r = await Sale.collection.updateOne(
    { request_id: documento.request_id },
    { $setOnInsert: documento },
    { upsert: true }
  );
  return { creada: Boolean(r.upsertedCount), request_id: documento.request_id };
}

async function reflejarVentaPorRequestId(requestId) {
  const id = String(requestId || '').trim().slice(0, 120);
  if (!id) return { encontrada: false, creada: false };
  const fila = await consultarPorRequestId(id);
  if (!fila) return { encontrada: false, creada: false };
  return { encontrada: true, ...await insertarSiFalta(fila) };
}

let ejecutando = false;
async function reconciliarVentas({ tamano = 100 } = {}) {
  if (ejecutando) return { omitido: 'Hay una conciliación en ejecución.' };
  ejecutando = true;
  const resumen = { consultadas: 0, creadas: 0, existentes: 0, errores: 0 };
  try {
    exigirMongoConectado();
    let cursor = '0';
    while (true) {
      const ventas = await consultarLote(cursor, tamano);
      for (const fila of ventas) {
        try {
          const r = await insertarSiFalta(fila);
          if (r.creada) resumen.creadas++;
          else resumen.existentes++;
        } catch (e) {
          resumen.errores++;
          console.error(`[B2] Error al reflejar venta PG ${fila.id}: ${e.message}`);
        }
        resumen.consultadas++;
      }
      if (ventas.length === 0 || ventas.length < tamano) break;
      cursor = String(ventas[ventas.length - 1].id);
    }
    if (resumen.creadas || resumen.errores) {
      console.log('[B2] Conciliación ventas Mongo:', resumen);
    }
    return resumen;
  } finally {
    ejecutando = false;
  }
}

let iniciado = false;
function iniciarProyeccionVentasMongo() {
  if (iniciado) return;
  iniciado = true;
  const ejecutar = () => {
    void reconciliarVentas().catch(err => console.error('[B2] Reintento programado:', err.message));
  };
  // Primera conciliación después del arranque; después una vez por minuto.
  const inicial = setTimeout(ejecutar, 12000);
  const periodico = setInterval(ejecutar, 60000);
  inicial.unref?.();
  periodico.unref?.();
}

module.exports = {
  reflejarVentaPorRequestId,
  reconciliarVentas,
  consultarLote,
  iniciarProyeccionVentasMongo
};
