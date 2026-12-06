'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const Stripe = require('stripe');
const { crearServicio } = require('../services/pagosStripe');

// ---- Dobles de prueba (sin base de datos ni internet) ----
const A = {
  fail(status, msg) { throw Object.assign(new Error(msg), { status }); },
  num: Number,
  convertItems: async (db, items) => items.map((i) => ({ producto_id: String(i.product_id), cantidad: Number(i.quantity) })),
};
function crearPool(respuestas = []) {
  const llamadas = [];
  return {
    llamadas,
    async query(sql, params) {
      llamadas.push({ sql: sql.replace(/\s+/g, ' ').trim(), params });
      for (const [patron, resp] of respuestas) if (sql.includes(patron)) return typeof resp === 'function' ? resp(params) : resp;
      return { rowCount: 0, rows: [] };
    },
  };
}
const PRODUCTOS = { rowCount: 2, rows: [
  { id: 1, nombre: 'Galletas', precio_venta: '10.50', unidad_codigo: 'pza', existencias: '20', reservado: '0' },
  { id: 2, nombre: 'Refresco', precio_venta: '3.33', unidad_codigo: 'pza', existencias: '20', reservado: '0' },
] };
const ITEMS = [{ product_id: 1, quantity: 2 }, { product_id: 2, quantity: 3 }]; // 21.00 + 9.99 = 30.99
const env = { STRIPE_WEBHOOK_SECRET: 'whsec_prueba', PUBLIC_BASE_URL: 'http://localhost:3000' };

test('el total se calcula en el servidor, en centavos exactos', async () => {
  const s = crearServicio({ pool: crearPool([['FROM productos', PRODUCTOS]]), A, obtenerStripe: () => null, env });
  assert.equal(await s.calcularTotalCentavos(ITEMS), 3099);
});

test('rechaza si no hay existencias suficientes', async () => {
  const pobre = { rowCount: 1, rows: [{ ...PRODUCTOS.rows[0], existencias: '1' }] };
  const s = crearServicio({ pool: crearPool([['FROM productos', pobre]]), A, obtenerStripe: () => null, env });
  await assert.rejects(s.calcularTotalCentavos([{ product_id: 1, quantity: 2 }]), { status: 409 });
});

test('rechaza producto inexistente', async () => {
  const s = crearServicio({ pool: crearPool([['FROM productos', { rowCount: 1, rows: [PRODUCTOS.rows[0]] }]]), A, obtenerStripe: () => null, env });
  await assert.rejects(s.calcularTotalCentavos(ITEMS), { status: 404 });
});

test('crearSesion: manda a Stripe el monto del servidor, en mxn, con expiración', async () => {
  let args;
  const stripe = { checkout: { sessions: { create: async (a) => { args = a; return { id: 'cs_test_abc', url: 'https://checkout.stripe.com/c/pay/cs_test_abc' }; } } } };
  const pool = crearPool([['FROM productos', PRODUCTOS]]);
  const s = crearServicio({ pool, A, obtenerStripe: () => stripe, env });
  const r = await s.crearSesion({ uid: 'u1', requestId: 'venta_1', items: ITEMS });
  assert.equal(args.line_items[0].price_data.unit_amount, 3099);
  assert.equal(args.line_items[0].price_data.currency, 'mxn');
  assert.equal(args.mode, 'payment');
  assert.equal(args.metadata.request_id, 'venta_1');
  assert.ok(args.expires_at > Date.now() / 1000);
  assert.equal(args.success_url, 'http://localhost:3000/api/pagos/gracias');
  assert.deepEqual(r, { session_id: 'cs_test_abc', estado: 'pendiente', url: 'https://checkout.stripe.com/c/pay/cs_test_abc', monto: 30.99 });
  assert.ok(pool.llamadas.some((c) => c.sql.startsWith('INSERT INTO pagos_stripe') && c.params[3] === 3099));
});

test('crearSesion: rechaza montos menores al mínimo', async () => {
  const barato = { rowCount: 1, rows: [{ ...PRODUCTOS.rows[1] }] };
  const s = crearServicio({ pool: crearPool([['FROM productos', barato]]), A, obtenerStripe: () => ({}), env });
  await assert.rejects(s.crearSesion({ uid: 'u1', requestId: 'v', items: [{ product_id: 2, quantity: 1 }] }), { status: 400 });
});

test('crearSesion: sin request_id falla', async () => {
  const s = crearServicio({ pool: crearPool(), A, obtenerStripe: () => ({}), env });
  await assert.rejects(s.crearSesion({ uid: 'u1', requestId: '', items: ITEMS }), { status: 400 });
});

test('crearSesion: reutiliza la sesión abierta del mismo carrito (evita doble cobro)', async () => {
  let creadas = 0;
  const stripe = { checkout: { sessions: {
    retrieve: async () => ({ id: 'cs_test_vieja', status: 'open', payment_status: 'unpaid', url: 'https://checkout.stripe.com/x' }),
    create: async () => { creadas++; return { id: 'cs_test_nueva', url: 'u' }; } } } };
  const pool = crearPool([['FROM productos', PRODUCTOS], ['FROM pagos_stripe', { rowCount: 1, rows: [{ session_id: 'cs_test_vieja' }] }]]);
  const s = crearServicio({ pool, A, obtenerStripe: () => stripe, env });
  const r = await s.crearSesion({ uid: 'u1', requestId: 'venta_1', items: ITEMS });
  assert.equal(r.session_id, 'cs_test_vieja');
  assert.equal(creadas, 0);
});

test('consultarEstado: marca pagado cuando Stripe confirma y el monto coincide', async () => {
  const fila = { session_id: 'cs_test_1', request_id: 'v1', usuario_firebase: 'u1', monto_centavos: 3099, estado: 'pendiente' };
  const pool = crearPool([['SELECT * FROM pagos_stripe', { rowCount: 1, rows: [fila] }]]);
  const stripe = { checkout: { sessions: { retrieve: async () => ({ payment_status: 'paid', amount_total: 3099, payment_intent: 'pi_1', status: 'complete' }) } } };
  const r = await crearServicio({ pool, A, obtenerStripe: () => stripe, env }).consultarEstado({ uid: 'u1', sessionId: 'cs_test_1' });
  assert.equal(r.estado, 'pagado');
  assert.ok(pool.llamadas.some((c) => c.sql.includes("SET estado='pagado'")));
});

test('consultarEstado: NO marca pagado si el monto de Stripe no coincide', async () => {
  const fila = { session_id: 'cs_test_1', request_id: 'v1', usuario_firebase: 'u1', monto_centavos: 3099, estado: 'pendiente' };
  const pool = crearPool([['SELECT * FROM pagos_stripe', { rowCount: 1, rows: [fila] }]]);
  const stripe = { checkout: { sessions: { retrieve: async () => ({ payment_status: 'paid', amount_total: 100, status: 'complete' }) } } };
  const r = await crearServicio({ pool, A, obtenerStripe: () => stripe, env }).consultarEstado({ uid: 'u1', sessionId: 'cs_test_1' });
  assert.equal(r.estado, 'pendiente');
});

test('consultarEstado: un usuario no puede ver el pago de otro (404)', async () => {
  const pool = crearPool(); // la consulta filtra por usuario y no devuelve filas
  await assert.rejects(crearServicio({ pool, A, obtenerStripe: () => ({}), env }).consultarEstado({ uid: 'otro', sessionId: 'cs_test_1' }), { status: 404 });
  assert.deepEqual(pool.llamadas[0].params, ['cs_test_1', 'otro']);
});

test('procesarEvento: pagado actualiza; sin pagar o evento desconocido no hacen nada', async () => {
  const pool = crearPool(); const s = crearServicio({ pool, A, obtenerStripe: () => ({}), env });
  await s.procesarEvento({ type: 'checkout.session.completed', data: { object: { id: 'cs_test_1', payment_status: 'unpaid', amount_total: 3099 } } });
  await s.procesarEvento({ type: 'otro.evento', data: { object: { id: 'x' } } });
  assert.equal(pool.llamadas.length, 0);
  await s.procesarEvento({ type: 'checkout.session.completed', data: { object: { id: 'cs_test_1', payment_status: 'paid', amount_total: 3099, payment_intent: 'pi_9' } } });
  assert.equal(pool.llamadas.length, 1);
  assert.deepEqual(pool.llamadas[0].params, ['cs_test_1', 'pi_9', 3099]);
  await s.procesarEvento({ type: 'checkout.session.expired', data: { object: { id: 'cs_test_2' } } });
  assert.match(pool.llamadas[1].sql, /estado='expirado'/);
});

// ---- Webhook con la librería REAL de Stripe (firma verdadera) ----
function resFalso() { const r = { codigo: 200 }; r.status = (c) => { r.codigo = c; return r; }; r.json = (o) => { r.cuerpo = o; return r; }; r.send = (t) => { r.cuerpo = t; return r; }; return r; }
const stripeReal = new Stripe('sk_test_clave_falsa_para_pruebas');
const EVENTO = JSON.stringify({ id: 'evt_1', object: 'event', type: 'checkout.session.completed',
  data: { object: { id: 'cs_test_1', object: 'checkout.session', payment_status: 'paid', amount_total: 3099, payment_intent: 'pi_1' } } });
const firmar = (cuerpo) => stripeReal.webhooks.generateTestHeaderString({ payload: cuerpo, secret: env.STRIPE_WEBHOOK_SECRET });

test('webhook: firma válida con cuerpo crudo => 200 y actualiza el pago', async () => {
  const pool = crearPool(); const s = crearServicio({ pool, A, obtenerStripe: () => stripeReal, env });
  const res = resFalso();
  await s.webhook({ body: Buffer.from(EVENTO), headers: { 'stripe-signature': firmar(EVENTO) } }, res);
  assert.equal(res.codigo, 200);
  assert.equal(pool.llamadas.length, 1);
});

test('webhook: firma inválida => 400 y no toca la base de datos', async () => {
  const pool = crearPool(); const s = crearServicio({ pool, A, obtenerStripe: () => stripeReal, env });
  const res = resFalso();
  await s.webhook({ body: Buffer.from(EVENTO), headers: { 'stripe-signature': 't=1,v1=abc' } }, res);
  assert.equal(res.codigo, 400);
  assert.equal(pool.llamadas.length, 0);
});

test('webhook: cuerpo alterado después de firmar => 400', async () => {
  const pool = crearPool(); const s = crearServicio({ pool, A, obtenerStripe: () => stripeReal, env });
  const res = resFalso();
  await s.webhook({ body: Buffer.from(EVENTO.replace('3099', '1')), headers: { 'stripe-signature': firmar(EVENTO) } }, res);
  assert.equal(res.codigo, 400);
});

test('webhook: si el cuerpo llega ya convertido a objeto (express.json antes) => 400', async () => {
  const pool = crearPool(); const s = crearServicio({ pool, A, obtenerStripe: () => stripeReal, env });
  const res = resFalso();
  await s.webhook({ body: JSON.parse(EVENTO), headers: { 'stripe-signature': firmar(EVENTO) } }, res);
  assert.equal(res.codigo, 400);
});

test('webhook: sin firma o sin STRIPE_WEBHOOK_SECRET => 400', async () => {
  const s = crearServicio({ pool: crearPool(), A, obtenerStripe: () => stripeReal, env: {} });
  const res = resFalso();
  await s.webhook({ body: Buffer.from(EVENTO), headers: { 'stripe-signature': firmar(EVENTO) } }, res);
  assert.equal(res.codigo, 400);
});

// =====================================================================
// Pago en línea de APARTADOS
// =====================================================================
const { reservasPagadas } = require('../services/pagosEnLinea');
const APARTADO = { rowCount: 1, rows: [{ id: 5, tipo: 'Apartado', estatus: 'Preparado', cliente_uid: 'c1', total: '98.88' }] };
const conApartado = (fila = {}) => ({ rowCount: 1, rows: [{ ...APARTADO.rows[0], ...fila }] });
const stripeConCreate = (registro) => ({ checkout: { sessions: { create: async (a) => { registro.args = a; return { id: 'cs_test_ap', url: 'https://checkout.stripe.com/ap' }; } } } });

test('apartado: crea la sesión con el total guardado en la reserva (98.88 => 9888 centavos)', async () => {
  const reg = {}; const pool = crearPool([['FROM reservas_pg', APARTADO]]);
  const s = crearServicio({ pool, A, obtenerStripe: () => stripeConCreate(reg), env });
  const r = await s.crearSesionApartado({ uid: 'c1', reservaId: '5' });
  assert.equal(reg.args.line_items[0].price_data.unit_amount, 9888);
  assert.equal(reg.args.client_reference_id, 'RESERVA:5');
  assert.deepEqual(r, { session_id: 'cs_test_ap', estado: 'pendiente', url: 'https://checkout.stripe.com/ap', monto: 98.88 });
  assert.ok(pool.llamadas.some((c) => c.sql.startsWith('INSERT INTO pagos_stripe') && c.params[1] === 'RESERVA:5' && c.params[3] === 9888));
});

test('apartado: un cliente NO puede pagar el apartado de otro (404)', async () => {
  const s = crearServicio({ pool: crearPool([['FROM reservas_pg', APARTADO]]), A, obtenerStripe: () => ({}), env });
  await assert.rejects(s.crearSesionApartado({ uid: 'otro', reservaId: '5' }), { status: 404 });
});

test('apartado: reserva inexistente => 404; id inválido => 400', async () => {
  const s = crearServicio({ pool: crearPool(), A, obtenerStripe: () => ({}), env });
  await assert.rejects(s.crearSesionApartado({ uid: 'c1', reservaId: '5' }), { status: 404 });
  await assert.rejects(s.crearSesionApartado({ uid: 'c1', reservaId: 'abc' }), { status: 400 });
  await assert.rejects(s.crearSesionApartado({ uid: 'c1', reservaId: '-3' }), { status: 400 });
});

test('apartado: solo Apartado y solo cuando la tienda ya lo preparó', async () => {
  const mk = (fila) => crearServicio({ pool: crearPool([['FROM reservas_pg', conApartado(fila)]]), A, obtenerStripe: () => ({}), env });
  await assert.rejects(mk({ tipo: 'Fiado' }).crearSesionApartado({ uid: 'c1', reservaId: '5' }), { status: 400 });
  await assert.rejects(mk({ estatus: 'Pendiente' }).crearSesionApartado({ uid: 'c1', reservaId: '5' }), /aún no ha sido preparado/);
  await assert.rejects(mk({ estatus: 'Pagado' }).crearSesionApartado({ uid: 'c1', reservaId: '5' }), { status: 409 });
  await assert.rejects(mk({ estatus: 'Rechazado' }).crearSesionApartado({ uid: 'c1', reservaId: '5' }), { status: 409 });
});

test('apartado: si ya está pagado NO se crea otra sesión (evita doble cobro)', async () => {
  let creadas = 0;
  const stripe = { checkout: { sessions: { create: async () => { creadas++; return {}; } } } };
  const pool = crearPool([['FROM reservas_pg', APARTADO], ["estado='pagado' LIMIT 1", { rowCount: 1, rows: [{ session_id: 'cs_test_vieja' }] }]]);
  const r = await crearServicio({ pool, A, obtenerStripe: () => stripe, env }).crearSesionApartado({ uid: 'c1', reservaId: '5' });
  assert.equal(r.estado, 'pagado');
  assert.equal(r.session_id, 'cs_test_vieja');
  assert.equal(creadas, 0);
});

test('webhook charge.refunded: reembolso TOTAL marca reembolsado; parcial se ignora', async () => {
  const pool = crearPool(); const s = crearServicio({ pool, A, obtenerStripe: () => ({}), env });
  await s.procesarEvento({ type: 'charge.refunded', data: { object: { refunded: false, payment_intent: 'pi_1' } } });
  assert.equal(pool.llamadas.length, 0);
  await s.procesarEvento({ type: 'charge.refunded', data: { object: { refunded: true, payment_intent: 'pi_1' } } });
  assert.match(pool.llamadas[0].sql, /estado='reembolsado'/);
  assert.deepEqual(pool.llamadas[0].params, ['pi_1']);
});

test('reservasPagadas: devuelve los ids pagados; sin tabla o con error => vacío (nunca rompe)', async () => {
  const ok = crearPool([['to_regclass', { rows: [{ t: 'pagos_stripe' }] }], ['FROM pagos_stripe', { rows: [{ request_id: 'RESERVA:5' }, { request_id: 'RESERVA:12' }] }]]);
  assert.deepEqual([...(await reservasPagadas(ok, ['5', 7, 12, 'x']))].sort((a, b) => a - b), [5, 12]);
  assert.deepEqual(ok.llamadas[1].params, [['RESERVA:5', 'RESERVA:7', 'RESERVA:12']]);
  assert.equal((await reservasPagadas(crearPool([['to_regclass', { rows: [{ t: null }] }]]), [5])).size, 0);
  const roto = { query: async () => { throw new Error('caída'); } };
  const origError = console.error; console.error = () => {};
  try { assert.equal((await reservasPagadas(roto, [5])).size, 0); } finally { console.error = origError; }
  assert.equal((await reservasPagadas(crearPool(), [])).size, 0);
});
