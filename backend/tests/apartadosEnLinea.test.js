'use strict';
// Prueba el servicio REAL de reservas (ya con el parche de Stripe) con una base de datos simulada.
const test = require('node:test');
const assert = require('node:assert/strict');
const service = require('../services/reservasPgService');

function crearDb({ reserva, pago = null, tabla = true }) {
  const llamadas = [];
  return {
    llamadas,
    async query(sql, params) {
      const q = sql.replace(/\s+/g, ' ').trim();
      llamadas.push({ sql: q, params });
      if (q.startsWith('SELECT * FROM reservas_pg WHERE id=$1')) return { rowCount: 1, rows: [reserva] };
      if (q.includes('to_regclass')) return { rows: [{ t: tabla ? 'pagos_stripe' : null }] };
      if (q.includes('FROM pagos_stripe')) return pago ? { rowCount: 1, rows: [pago] } : { rowCount: 0, rows: [] };
      if (q.includes('FROM reserva_detalles_pg')) return { rowCount: 1, rows: [{ producto_id: 1, cantidad: '2', precio_unitario: '49.44', subtotal: '98.88', nombre: 'Agua', unidad_codigo: 'pza' }] };
      if (q.includes('FROM productos WHERE id=ANY')) return { rowCount: 1, rows: [{ id: 1, nombre: 'Agua', unidad_codigo: 'pza', existencias: '10', reservado: '2', precio_venta: '49.44', activo: true }] };
      if (q.startsWith('INSERT INTO ventas_pg')) return { rowCount: 1, rows: [{ id: 77, total: '98.88' }] };
      if (q.startsWith('UPDATE productos')) return { rowCount: 1, rows: [{ id: 1 }] };
      if (q.startsWith('UPDATE reservas_pg SET estatus=$2')) return { rowCount: 1, rows: [{ id: 5, estatus: params[1] }] };
      if (q.startsWith("UPDATE reservas_pg SET estatus='Rechazado'")) return { rowCount: 1, rows: [{ id: 5, estatus: 'Rechazado' }] };
      return { rowCount: 1, rows: [{}] };
    },
  };
}
const RESERVA = { id: 5, tipo: 'Apartado', estatus: 'Preparado', total: '98.88', cliente_nombre: 'Ana', referencia_origen: 'REF-5' };
const PAGO = { session_id: 'cs_test_1', monto_centavos: 9888 };

test('entregar: apartado PAGADO EN LÍNEA se entrega sin pedir dinero, como Tarjeta, y enlaza el pago', async () => {
  const db = crearDb({ reserva: RESERVA, pago: PAGO });
  const r = await service.entregar(db, 5, {}, 'staff1'); // sin tipoPago ni montoRecibido
  const venta = db.llamadas.find((c) => c.sql.startsWith('INSERT INTO ventas_pg'));
  assert.equal(venta.params[4], 'Tarjeta');
  assert.equal(venta.params[5], 'Pagado');
  const enlace = db.llamadas.find((c) => c.sql.startsWith('UPDATE pagos_stripe SET venta_request_id'));
  assert.deepEqual(enlace.params, ['cs_test_1', 'RESERVA:5']);
  assert.equal(r.cambio, 0);
  assert.equal(r.reserva.estatus, 'Pagado');
});

test('entregar: ignora lo que mande el personal si ya estaba pagado (no se cobra de nuevo)', async () => {
  const db = crearDb({ reserva: RESERVA, pago: PAGO });
  await service.entregar(db, 5, { tipoPago: 'Efectivo', montoRecibido: 1 }, 'staff1');
  assert.equal(db.llamadas.find((c) => c.sql.startsWith('INSERT INTO ventas_pg')).params[4], 'Tarjeta');
});

test('entregar: SIN pago en línea sigue exigiendo el importe (comportamiento de siempre)', async () => {
  await assert.rejects(service.entregar(crearDb({ reserva: RESERVA }), 5, {}, 's'), { status: 400 });
  await assert.rejects(service.entregar(crearDb({ reserva: RESERVA }), 5, { tipoPago: 'Efectivo', montoRecibido: 50 }, 's'), /insuficiente/);
  const db = crearDb({ reserva: RESERVA });
  const r = await service.entregar(db, 5, { tipoPago: 'Efectivo', montoRecibido: 100 }, 's');
  assert.equal(r.cambio, 1.12);
  assert.equal(db.llamadas.find((c) => c.sql.startsWith('INSERT INTO ventas_pg')).params[4], 'Efectivo');
});

test('entregar: si la tabla pagos_stripe no existe todo funciona como antes', async () => {
  const db = crearDb({ reserva: RESERVA, tabla: false });
  const r = await service.entregar(db, 5, { tipoPago: 'Efectivo', montoRecibido: 98.88 }, 's');
  assert.equal(r.reserva.estatus, 'Pagado');
  assert.ok(!db.llamadas.some((c) => c.sql.includes('FROM pagos_stripe')));
});

test('entregar: monto pagado distinto al total => 409 (no entrega)', async () => {
  const db = crearDb({ reserva: RESERVA, pago: { session_id: 'cs_test_1', monto_centavos: 100 } });
  await assert.rejects(service.entregar(db, 5, {}, 's'), { status: 409 });
  assert.ok(!db.llamadas.some((c) => c.sql.startsWith('INSERT INTO ventas_pg')));
});

test('cancelar: un apartado pagado en línea NO se puede cancelar (hay que reembolsar primero)', async () => {
  await assert.rejects(service.cancelar(crearDb({ reserva: RESERVA, pago: PAGO }), 5, 's'), /pagado en linea/);
});

test('cancelar: sin pago en línea se cancela normal', async () => {
  const r = await service.cancelar(crearDb({ reserva: { ...RESERVA, estatus: 'Pendiente' } }), 5, 's');
  assert.equal(r.estatus, 'Rechazado');
});
