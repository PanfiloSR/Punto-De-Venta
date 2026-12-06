'use strict';
const express = require('express');
const permitirRoles = require('../middleware/permitirRoles');
const router = express.Router();

// Firebase JWT + rol REAL de MongoDB, validados por el middleware existente.
const acceso = permitirRoles('Administrador', 'Superadministrador', 'Vendedor', 'Empleado', 'Consultor');

router.post('/', ...acceso, async (req, res) => {
  const pregunta = String(req.body?.pregunta || '').trim();
  if (pregunta.length < 3 || pregunta.length > 500) {
    return res.status(400).json({error:'La pregunta debe tener entre 3 y 500 caracteres.'});
  }
  const clave = process.env.INTERNAL_API_KEY;
  if (!clave) return res.status(503).json({error:'Falta la clave interna del servicio.'});
  const rol = String(req.rol || '').toLowerCase();
  if (!['administrador','superadministrador','vendedor','empleado','consultor'].includes(rol)) {
    return res.status(403).json({error:'No tienes permiso para consultar el agente interno.'});
  }
  const url = String(process.env.FASTAPI_URL || 'http://127.0.0.1:8000').replace(/\/+$/, '');
  try {
    const respuesta = await fetch(`${url}/agente`, {
      method: 'POST',
      headers: {'Content-Type':'application/json', 'X-Internal-Api-Key': clave},
      body: JSON.stringify({pregunta, rol}),
      signal: AbortSignal.timeout(55000),
    });
    let datos;
    try {datos = await respuesta.json();} catch {datos = {error:'Respuesta inválida de FastAPI'};}
    return res.status(respuesta.status).json(datos);
  } catch (error) {
    console.error('[Agente interno]', error.message);
    return res.status(503).json({error:'No se pudo comunicar con el agente interno.'});
  }
});
// B5: audio PCM16 mono, separado de la ruta de preguntas.
router.post('/voz', ...acceso, express.raw({type: 'application/octet-stream', limit: '1mb'}), async (req, res) => {
  if (!Buffer.isBuffer(req.body) || req.body.length < 1600 || req.body.length > 960000 || req.body.length % 2 !== 0) {
    return res.status(400).json({error: 'Audio inválido o demasiado largo (máximo 30 segundos).'});
  }
  const clave = process.env.INTERNAL_API_KEY;
  if (!clave) return res.status(503).json({error: 'Servicio de voz no configurado.'});
  const url = String(process.env.FASTAPI_URL || 'http://127.0.0.1:8000').replace(/\/+$/, '');
  try {
    const respuesta = await fetch(`${url}/agente/voz`, {
      method: 'POST',
      headers: {'Content-Type': 'application/octet-stream', 'X-Internal-Api-Key': clave},
      body: req.body,
      signal: AbortSignal.timeout(55000),
    });
    const datos = await respuesta.json();
    return res.status(respuesta.status).json(datos);
  } catch (error) {
    console.error('[Agente voz]', error.name);
    return res.status(503).json({error: 'No se pudo comunicar con el servicio de voz.'});
  }
});
module.exports = router;
