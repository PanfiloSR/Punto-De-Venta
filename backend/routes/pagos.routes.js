'use strict';
const express = require('express');
const A = require('../services/pgAdaptador');
const permitirRoles = require('../middleware/permitirRoles');
const { obtenerStripe } = require('../services/stripeCliente');
const { crearServicio } = require('../services/pagosStripe');
const paginas = require('../services/paginasPago');

// Seguridad: jamás arrancar el servidor con una clave de producción.
if ((process.env.STRIPE_SECRET_KEY || '').startsWith('sk_live')) {
  throw new Error('STRIPE_SECRET_KEY es de producción (sk_live). Este proyecto solo admite sk_test_.');
}

const servicio = crearServicio({ pool: A.pool, A, obtenerStripe });
servicio.asegurarTabla().catch((e) => console.error('[Stripe] No se pudo crear pagos_stripe:', e.message));

const router = express.Router();
const personal = permitirRoles('Administrador', 'Superadministrador', 'Vendedor', 'Empleado');
const personalYCliente = permitirRoles('Administrador', 'Superadministrador', 'Vendedor', 'Empleado', 'Cliente');
const soloCliente = permitirRoles('Cliente');

// Errores: los de Stripe no se muestran completos al cliente (se registran en el servidor).
function responderError(res, e) {
  if (e && e.status) return res.status(e.status).json({ error: e.message });
  console.error('[Stripe]', e && e.message);
  if (e && e.type && String(e.type).startsWith('Stripe')) {
    return res.status(502).json({ error: 'No se pudo comunicar con Stripe. Intenta de nuevo.' });
  }
  return res.status(500).json({ error: 'No fue posible procesar el pago.' });
}

// POST /api/pagos/crear-sesion  { request_id, items:[{product_id, quantity}] }
router.post('/crear-sesion', ...personal, async (req, res) => {
  try {
    const r = await servicio.crearSesion({ uid: req.user.uid, requestId: req.body && req.body.request_id, items: req.body && req.body.items });
    res.status(201).json(r);
  } catch (e) { responderError(res, e); }
});

// POST /api/pagos/apartado/:id/crear-sesion   (el cliente paga su apartado ya preparado)
router.post('/apartado/:id/crear-sesion', ...soloCliente, async (req, res) => {
  try {
    res.status(201).json(await servicio.crearSesionApartado({ uid: req.user.uid, reservaId: req.params.id }));
  } catch (e) { responderError(res, e); }
});

// GET /api/pagos/estado/:sessionId  (cada usuario solo ve sus propios pagos)
router.get('/estado/:sessionId', ...personalYCliente, async (req, res) => {
  try {
    const sessionId = String(req.params.sessionId || '');
    if (!/^cs_test_[A-Za-z0-9_]+$/.test(sessionId)) return res.status(400).json({ error: 'Identificador de sesión inválido.' });
    res.json(await servicio.consultarEstado({ uid: req.user.uid, sessionId }));
  } catch (e) { responderError(res, e); }
});

// Páginas públicas (sin datos sensibles). /embebido solo contiene la clave PÚBLICA de Stripe.
router.get('/embebido', (req, res) => res.set('Cache-Control', 'no-store').type('html').send(paginas.embebida(process.env.STRIPE_PUBLISHABLE_KEY)));
router.get('/gracias', (req, res) => res.type('html').send(paginas.pagina('Pago recibido', 'Ya puedes volver al punto de venta.')));
router.get('/cancelado', (req, res) => res.type('html').send(paginas.pagina('Pago cancelado', 'No se realizó ningún cobro. Puedes intentarlo de nuevo desde el punto de venta.')));

module.exports = { router, webhook: servicio.webhook };
