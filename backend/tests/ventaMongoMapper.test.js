'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { documentoVentaDesdePG } = require('../services/ventaMongoMapper');

const fila = {
  id: '27', request_id: 'VENTA-PRUEBA-01', usuario_firebase: 'firebase-vendedor-01',
  cliente: 'Cliente de prueba', origen: 'Venta directa', tipo_pago: 'Efectivo',
  estatus: 'Pagado', total: '42.50', creado_en: '2026-12-01T20:00:00.000Z',
  pagado_en: '2026-12-01T20:00:00.000Z',
  items: [{ product_id: 'pg:1', name: 'Arroz', price: '21.25', quantity: '2', total: '42.50' }]
};

test('B2: copia conserva vendedor, solicitud, precio, cantidad y fecha', () => {
  const d = documentoVentaDesdePG(fila);
  assert.equal(d.request_id, fila.request_id);
  assert.equal(d.pg_venta_id, '27');
  assert.equal(d.user_id, 'firebase-vendedor-01');
  assert.equal(d.vendedor_uid, 'firebase-vendedor-01');
  assert.equal(d.total, 42.5);
  assert.equal(d.items[0].quantity, 2);
  assert.equal(d.items[0].price, 21.25);
  assert.equal(d.items[0].product_id, 'pg:1');
  assert.equal(d.createdAt.toISOString(), fila.creado_en);
});

test('B2: no refleja ventas sin vendedor ni request_id', () => {
  assert.throws(() => documentoVentaDesdePG({ ...fila, usuario_firebase: '' }), /vendedor/);
  assert.throws(() => documentoVentaDesdePG({ ...fila, request_id: '' }), /request_id/);
});

test('B2: no refleja fiados, apartados ni operaciones sin detalle', () => {
  assert.throws(() => documentoVentaDesdePG({ ...fila, estatus: 'Fiado' }), /directas confirmadas/);
  assert.throws(() => documentoVentaDesdePG({ ...fila, items: [] }), /detalle/);
});
