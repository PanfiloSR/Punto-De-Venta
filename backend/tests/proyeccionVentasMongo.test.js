'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const Module = require('node:module');

const fila = {
  id: '12', request_id: 'IDEMPOTENTE-12', usuario_firebase: 'uid-123',
  cliente: 'Cliente', origen: 'Venta directa', tipo_pago: 'Efectivo',
  estatus: 'Pagado', total: '25.00', creado_en: new Date('2026-12-01T00:00:00Z'),
  pagado_en: new Date('2026-12-01T00:00:00Z'),
  items: [{ product_id: 'pg:1', name: 'Arroz', price: 25, quantity: 1, total: 25 }]
};
const documentos = new Map();
const mongoose = { connection: { readyState: 1 } };
const Sale = { collection: { async updateOne(filtro, act, opciones) {
  assert.equal(opciones.upsert, true);
  assert.ok(act.$setOnInsert);
  const id = filtro.request_id;
  if (documentos.has(id)) return { upsertedCount: 0 };
  documentos.set(id, act.$setOnInsert);
  return { upsertedCount: 1 };
} } };
const A = { pool: { async query(sql, args) {
  assert.match(sql, /FROM ventas_pg/);
  if (sql.includes('v.request_id = $1')) return {rows: args[0] === fila.request_id ? [fila] : []};
  if (sql.includes('v.id > $1')) return {rows: BigInt(args[0]) < BigInt(fila.id) ? [fila] : []};
  throw new Error('SQL inesperado');
} } };

const original = Module._load;
Module._load = function(request, parent, isMain) {
  if (request === 'mongoose') return mongoose;
  if (request === '../models/Sale') return Sale;
  if (request === './pgAdaptador') return A;
  return original.call(this, request, parent, isMain);
};
let servicio;
try { servicio = require('../services/proyeccionVentasMongo'); }
finally { Module._load = original; }

test('B2: dos proyecciones con el mismo request_id crean una sola copia', async () => {
  const uno = await servicio.reflejarVentaPorRequestId(fila.request_id);
  const dos = await servicio.reflejarVentaPorRequestId(fila.request_id);
  assert.equal(uno.creada, true);
  assert.equal(dos.creada, false);
  assert.equal(documentos.size, 1);
  assert.equal(documentos.get(fila.request_id).vendedor_uid, fila.usuario_firebase);
});

test('B2: la reconciliación de reinicio no duplica', async () => {
  const estado = await servicio.reconciliarVentas();
  assert.equal(estado.creadas, 0);
  assert.equal(estado.existentes, 1);
  assert.equal(documentos.size, 1);
});

test('B2: si MongoDB falla, se deja pendiente para reintento', async () => {
  mongoose.connection.readyState = 0;
  await assert.rejects(() => servicio.reflejarVentaPorRequestId(fila.request_id), /MongoDB no conectado/);
  mongoose.connection.readyState = 1;
});
