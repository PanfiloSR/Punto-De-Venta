'use strict';
// Emisor de eventos de seguridad hacia FastAPI (/seguridad/eventos).
// Es "fire-and-forget": nunca bloquea ni rompe el flujo de login si FastAPI está caído.

const FASTAPI_URL = String(process.env.FASTAPI_URL || 'http://127.0.0.1:8000').replace(/\/+$/, '');

function normalizarIp(ip) {
  return String(ip || '').replace(/^::ffff:/, '').slice(0, 45);
}

// Construye un evento con los datos que SOLO el servidor puede dar de forma confiable.
function eventoDesdeRequest(req, tipo, extra = {}) {
  return {
    tipo,
    ip: normalizarIp(req.ip),
    user_agent: String(req.get('user-agent') || '').slice(0, 255),
    ...extra,
  };
}

function emitirEvento(evento) {
  const clave = process.env.INTERNAL_API_KEY;
  if (!clave || process.env.SEGURIDAD_HABILITADA === 'false') return;
  fetch(`${FASTAPI_URL}/seguridad/eventos`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'X-Internal-Api-Key': clave },
    body: JSON.stringify({ ...evento, fecha: new Date().toISOString() }),
    signal: AbortSignal.timeout(3000),
  }).catch((error) => console.warn('[Seguridad] No se pudo emitir el evento:', error.name));
}

module.exports = { emitirEvento, eventoDesdeRequest };
