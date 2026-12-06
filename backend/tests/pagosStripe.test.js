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