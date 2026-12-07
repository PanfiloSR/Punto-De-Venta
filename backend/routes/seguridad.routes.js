'use strict';
const express = require('express');
const verificarJWT = require('../middleware/verificarJWT');
const permitirRoles = require('../middleware/permitirRoles');
const { emitirEvento, eventoDesdeRequest } = require('../services/seguridadEventos');

const router = express.Router();

// Limitador simple por IP en memoria (evita que alguien inunde de eventos falsos).
function limitar(max, ventanaMs) {
  const golpes = new Map();
  setInterval(() => {
    const corte = Date.now() - ventanaMs;
    for (const [ip, g] of golpes) if (g.inicio < corte) golpes.delete(ip);
  }, ventanaMs).unref();
  return (req, res, next) => {
    const ahora = Date.now();
    let g = golpes.get(req.ip);
    if (!g || ahora - g.inicio > ventanaMs) {
      g = { inicio: ahora, n: 0 };
      golpes.set(req.ip, g);
    }
    if (++g.n > max) return res.status(429).json({ error: 'Demasiadas solicitudes.' });
    return next();
  };
}

// Flutter lo llama tras un login correcto. Usuario y rol salen del token verificado, no del cliente.
router.post('/login-exitoso', verificarJWT, (req, res) => {
  emitirEvento(eventoDesdeRequest(req, 'login_ok', { usuario: req.user.email, rol: req.user.rol }));
  res.status(204).end();
});

// Flutter lo llama cuando Firebase rechaza credenciales. No hay token: la IP la pone el servidor.
router.post('/login-fallido', limitar(10, 60_000), (req, res) => {
  const email = String(req.body?.email || '').trim().slice(0, 120);
  if (!email) return res.status(400).json({ error: 'Falta el correo.' });
  emitirEvento(eventoDesdeRequest(req, 'login_fail', { usuario: email, detalle: 'credenciales inválidas' }));
  return res.status(204).end();
});

// Alertas recientes para una futura pantalla de administración en Flutter.
router.get('/alertas', ...permitirRoles('Administrador', 'Superadministrador'), async (req, res) => {
  const clave = process.env.INTERNAL_API_KEY;
  if (!clave) return res.status(503).json({ error: 'Falta la clave interna del servicio.' });
  const url = String(process.env.FASTAPI_URL || 'http://127.0.0.1:8000').replace(/\/+$/, '');
  const limite = Math.min(Math.max(parseInt(req.query.limite, 10) || 50, 1), 200);
  try {
    const r = await fetch(`${url}/seguridad/alertas?limite=${limite}`, {
      headers: { 'X-Internal-Api-Key': clave },
      signal: AbortSignal.timeout(10000),
    });
    return res.status(r.status).json(await r.json());
  } catch (error) {
    console.error('[Seguridad] Alertas:', error.message);
    return res.status(503).json({ error: 'No se pudo consultar el agente de seguridad.' });
  }
});

module.exports = router;
