'use strict';
// Lógica de pagos con Stripe Checkout (modo prueba).
// Se construye con "dependencias" (pool, adaptador, stripe) para poder probarla sin internet.

const SQL_TABLA = `
CREATE TABLE IF NOT EXISTS pagos_stripe (
  session_id        TEXT PRIMARY KEY,
  request_id        TEXT NOT NULL,
  usuario_firebase  TEXT NOT NULL,
  monto_centavos    INTEGER NOT NULL,
  moneda            TEXT NOT NULL DEFAULT 'mxn',
  estado            TEXT NOT NULL DEFAULT 'pendiente',
  payment_intent    TEXT,
  venta_request_id  TEXT,
  creado_en         TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  actualizado_en    TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_pagos_stripe_request ON pagos_stripe(request_id);`;

function crearServicio({ pool, A, obtenerStripe, env = process.env }) {
  const minCentavos = () => Number(env.STRIPE_MIN_CENTAVOS) || 1000; // $10.00 MXN (confirmar en docs de Stripe)
  const baseUrl = () => String(env.PUBLIC_BASE_URL || 'http://localhost:3000').replace(/\/+$/, '');

  // 1) Crea la tabla si no existe (así no tienes que correr SQL a mano).
  async function asegurarTabla() { await pool.query(SQL_TABLA); }

  // 2) Calcula el total EN EL SERVIDOR con los precios de PostgreSQL
  //    (misma regla que POST /api/ventas). Nunca se usa el precio que manda el cliente.
  async function calcularTotalCentavos(items) {
    const raw = await A.convertItems(pool, items);
    const qty = new Map();
    for (const x of raw) qty.set(x.producto_id, (qty.get(x.producto_id) || 0) + x.cantidad);
    const ids = [...qty.keys()].sort((a, b) => Number(a) - Number(b));
    const r = await pool.query(
      'SELECT id,nombre,precio_venta,unidad_codigo,existencias,reservado FROM productos WHERE id=ANY($1::bigint[]) AND activo=TRUE',
      [ids]);
    if (r.rowCount !== ids.length) A.fail(404, 'Producto no encontrado.');
    let total = 0;
    for (const p of r.rows) {
      const q = qty.get(String(p.id));
      if (p.unidad_codigo === 'pza' && !Number.isInteger(q)) A.fail(400, `${p.nombre}: cantidad entera requerida.`);
      if (A.num(p.existencias) - A.num(p.reservado) + 1e-8 < q) A.fail(409, `Existencias insuficientes: ${p.nombre}`);
      total += Math.round(A.num(p.precio_venta) * q * 100) / 100;
    }
    total = Math.round(total * 100) / 100;
    return Math.round(total * 100);
  }

  // 3) Abre (o reutiliza) la sesión de pago de Stripe para un cobro identificado por reqId.
  //    embebido=true  -> Embedded Checkout (formulario dentro de tu app; devuelve client_secret)
  //    embebido=false -> Checkout alojado por Stripe (devuelve url)
  async function abrirSesion({ uid, reqId, centavos, nombre, embebido = false }) {
    const stripe = obtenerStripe();
    const monto = centavos / 100;
    const respuesta = (s, estado) => embebido
      ? { session_id: s.id, estado, client_secret: s.client_secret, url: null, monto }
      : { session_id: s.id, estado, url: s.url, monto };

    const prev = await pool.query(
      `SELECT session_id FROM pagos_stripe
        WHERE request_id=$1 AND usuario_firebase=$2 AND monto_centavos=$3
          AND estado IN ('pendiente','pagado') AND creado_en > NOW() - INTERVAL '25 minutes'
        ORDER BY creado_en DESC LIMIT 1`, [reqId, uid, centavos]);
    if (prev.rowCount) {
      const s = await stripe.checkout.sessions.retrieve(prev.rows[0].session_id);
      if (s.payment_status === 'paid') return { session_id: s.id, estado: 'pagado', url: null, monto };
      // Se reutiliza solo si sirve para este modo (una sesión "alojada" no tiene client_secret).
      if (s.status === 'open' && (!embebido || s.client_secret)) return respuesta(s, 'pendiente');
    }

    const base = {
      mode: 'payment',
      line_items: [{ quantity: 1, price_data: { currency: 'mxn', unit_amount: centavos, product_data: { name: nombre } } }],
      client_reference_id: reqId,
      metadata: { request_id: reqId, uid },
      expires_at: Math.floor(Date.now() / 1000) + 30 * 60, // 30 min
    };
    let sesion;
    if (embebido) {
      const params = { ...base, return_url: `${baseUrl()}/api/pagos/gracias?session_id={CHECKOUT_SESSION_ID}` };
      try {
        sesion = await stripe.checkout.sessions.create({ ...params, ui_mode: 'embedded_page' });
      } catch (e) {
        // Versiones anteriores de la API llaman a este modo "embedded".
        if (e && /ui_mode/i.test(String(e.message))) sesion = await stripe.checkout.sessions.create({ ...params, ui_mode: 'embedded' });
        else throw e;
      }
    } else {
      sesion = await stripe.checkout.sessions.create({
        ...base, success_url: `${baseUrl()}/api/pagos/gracias`, cancel_url: `${baseUrl()}/api/pagos/cancelado`,
      });
    }
    await pool.query(
      'INSERT INTO pagos_stripe(session_id,request_id,usuario_firebase,monto_centavos) VALUES($1,$2,$3,$4)',
      [sesion.id, reqId, uid, centavos]);
    return respuesta(sesion, 'pendiente');
  }

  // 3a) Cobro de una venta en caja (carrito): el total se recalcula en el servidor.
  async function crearSesion({ uid, requestId, items }) {
    const reqId = String(requestId || '').trim().slice(0, 120);
    if (!reqId) A.fail(400, 'Falta request_id.');
    const centavos = await calcularTotalCentavos(items);
    if (centavos < minCentavos()) {
      A.fail(400, `Stripe requiere un cobro mínimo de $${(minCentavos() / 100).toFixed(2)} MXN.`);
    }
    return abrirSesion({ uid, reqId, centavos, nombre: 'Compra en tienda' });
  }

  // 3b) Pago en línea de un APARTADO. Solo el dueño, solo si la tienda ya lo preparó.
  //     El monto es el total guardado en la reserva (nunca lo manda el cliente).
  async function crearSesionApartado({ uid, reservaId }) {
    const id = Number(reservaId);
    if (!Number.isSafeInteger(id) || id < 1) A.fail(400, 'Identificador de apartado inválido.');
    const r = await pool.query('SELECT id,tipo,estatus,cliente_uid,total FROM reservas_pg WHERE id=$1', [id]);
    if (!r.rowCount || r.rows[0].cliente_uid !== uid) A.fail(404, 'Apartado no encontrado.'); // no revela si existe
    const s = r.rows[0];
    if (s.tipo !== 'Apartado') A.fail(400, 'Solo los apartados se pagan en línea.');
    if (s.estatus === 'Pendiente') A.fail(409, 'Tu apartado aún no ha sido preparado por la tienda. Podrás pagarlo cuando esté listo.');
    if (s.estatus !== 'Preparado') A.fail(409, 'Este apartado ya no se puede pagar en línea.');
    const reqId = `RESERVA:${id}`;
    const centavos = Math.round(Number(s.total) * 100);

    // Si ya está pagado no se crea otra sesión (evita cobrar dos veces).
    const pagada = await pool.query(`SELECT session_id FROM pagos_stripe WHERE request_id=$1 AND estado='pagado' LIMIT 1`, [reqId]);
    if (pagada.rowCount) return { session_id: pagada.rows[0].session_id, estado: 'pagado', url: null, monto: centavos / 100 };

    if (centavos < minCentavos()) {
      A.fail(400, `Stripe requiere un cobro mínimo de $${(minCentavos() / 100).toFixed(2)} MXN.`);
    }
    return abrirSesion({ uid, reqId, centavos, nombre: `Apartado #${id}`, embebido: true });
  }

  // 4) Estado del pago. Si sigue pendiente, se le pregunta directamente a Stripe
  //    (así funciona aunque el webhook tarde o no esté configurado en local).
  async function consultarEstado({ uid, sessionId }) {
    const r = await pool.query('SELECT * FROM pagos_stripe WHERE session_id=$1 AND usuario_firebase=$2', [sessionId, uid]);
    if (!r.rowCount) A.fail(404, 'Pago no encontrado.');
    let fila = r.rows[0];
    if (fila.estado === 'pendiente') {
      const s = await obtenerStripe().checkout.sessions.retrieve(sessionId);
      if (s.payment_status === 'paid' && s.amount_total === fila.monto_centavos) {
        await pool.query(`UPDATE pagos_stripe SET estado='pagado',payment_intent=$2,actualizado_en=NOW() WHERE session_id=$1 AND estado='pendiente'`,
          [sessionId, s.payment_intent || null]);
        fila = { ...fila, estado: 'pagado' };
      } else if (s.status === 'expired') {
        await pool.query(`UPDATE pagos_stripe SET estado='expirado',actualizado_en=NOW() WHERE session_id=$1 AND estado='pendiente'`, [sessionId]);
        fila = { ...fila, estado: 'expirado' };
      }
    }
    return { session_id: fila.session_id, estado: fila.estado, monto: fila.monto_centavos / 100, request_id: fila.request_id };
  }

  // 5) Eventos que Stripe envía al webhook (ya con la firma verificada).
  async function procesarEvento(evento) {
    const s = evento.data && evento.data.object;
    if (!s) return;
    if (evento.type === 'checkout.session.completed' || evento.type === 'checkout.session.async_payment_succeeded') {
      if (s.payment_status === 'paid') {
        await pool.query(
          `UPDATE pagos_stripe SET estado='pagado',payment_intent=$2,actualizado_en=NOW()
            WHERE session_id=$1 AND monto_centavos=$3 AND estado='pendiente'`,
          [s.id, s.payment_intent || null, s.amount_total]);
      }
    } else if (evento.type === 'charge.refunded') {
      // Reembolso TOTAL hecho desde el panel de Stripe: libera el apartado para poder cancelarlo.
      if (s.refunded === true && s.payment_intent) {
        await pool.query(`UPDATE pagos_stripe SET estado='reembolsado',actualizado_en=NOW() WHERE payment_intent=$1 AND estado='pagado'`, [s.payment_intent]);
      }
    } else if (evento.type === 'checkout.session.expired') {
      await pool.query(`UPDATE pagos_stripe SET estado='expirado',actualizado_en=NOW() WHERE session_id=$1 AND estado='pendiente'`, [s.id]);
    }
  }

  // 6) Manejador del webhook. REQUIERE el cuerpo crudo (Buffer): ver server.js.
  async function webhook(req, res) {
    let evento;
    try {
      evento = obtenerStripe().webhooks.constructEvent(req.body, req.headers['stripe-signature'], env.STRIPE_WEBHOOK_SECRET);
    } catch (e) {
      console.warn('[Stripe webhook] firma inválida o sin configurar:', e.message);
      return res.status(400).send('Firma de webhook inválida.');
    }
    try {
      await procesarEvento(evento);
      return res.json({ recibido: true });
    } catch (e) {
      console.error('[Stripe webhook] error al procesar:', e.message);
      return res.status(500).json({ error: 'No se pudo procesar el evento.' }); // Stripe reintentará
    }
  }

  return { asegurarTabla, calcularTotalCentavos, crearSesion, crearSesionApartado, consultarEstado, procesarEvento, webhook };
}

module.exports = { crearServicio };
