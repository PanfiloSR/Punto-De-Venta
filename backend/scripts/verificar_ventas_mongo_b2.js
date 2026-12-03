'use strict';
/**
 * B2 - Comprobación de solo lectura. No cambia stock, ventas ni MongoDB.
 * Ejecutar desde backend: node scripts/verificar_ventas_mongo_b2.js
 */
require('dotenv').config();
const mongoose = require('mongoose');
const Sale = require('../models/Sale');
const pool = require('../config/postgres');
const { consultarLote } = require('../services/proyeccionVentasMongo');

async function main() {
  if (!process.env.MONGO_URI) throw new Error('Falta MONGO_URI en backend/.env');
  await mongoose.connect(process.env.MONGO_URI);
  const r = { ventas_pg_directas_pagadas: 0, copiadas_en_mongo: 0, pendientes: 0, inconsistencias: 0, ejemplos_pendientes: [] };
  let cursor = '0';
  while (true) {
    const lote = await consultarLote(cursor, 100);
    for (const v of lote) {
      r.ventas_pg_directas_pagadas++;
      const copia = await Sale.findOne({ request_id: v.request_id }).lean();
      if (!copia) {
        r.pendientes++;
        if (r.ejemplos_pendientes.length < 5) r.ejemplos_pendientes.push(`pg:${v.id}`);
      } else if (String(copia.pg_venta_id || '') !== String(v.id) ||
                 String(copia.user_id || '') !== String(v.usuario_firebase || '') ||
                 Math.abs(Number(copia.total) - Number(v.total)) > 0.009 ||
                 (copia.items || []).length !== (v.items || []).length) {
        r.inconsistencias++;
        if (r.ejemplos_pendientes.length < 5) r.ejemplos_pendientes.push(`pg:${v.id} (no coincide)`);
      } else {
        r.copiadas_en_mongo++;
      }
    }
    if (lote.length < 100) break;
    cursor = String(lote[lote.length - 1].id);
  }
  console.log('\n[B2] Verificación de ventas PostgreSQL -> MongoDB');
  console.log(JSON.stringify(r, null, 2));
  console.log('\nNo se realizaron escrituras ni descuentos de inventario.');
  if (r.pendientes || r.inconsistencias) process.exitCode = 1;
}

main().catch(e => { console.error('[B2] Falló verificación:', e.message); process.exitCode = 1; })
  .finally(async () => { await Promise.allSettled([mongoose.disconnect(), pool.end()]); });
