'use strict';
const express = require('express');
const router = express.Router();
const pool = require('../config/postgres');
const permitirRoles = require('../middleware/permitirRoles');
const servicio = require('../services/reservasPgService');
const personal = permitirRoles('Administrador', 'Superadministrador', 'Vendedor', 'Empleado');

// Separado de PG_OPERACIONES_HABILITADAS. No activar hasta probar y decidir el corte.
function habilitado(req, res, next) {
  if (process.env.PG_RESERVAS_HABILITADAS !== 'true') return res.status(503).json({
    error: 'Fiados y apartados PostgreSQL desactivados. Flutter continúa trabajando con MongoDB.'
  });
  next();
}
async function ejecutarTransaccion(req, res, op, success = 200) {
  const db = await pool.connect();
  let iniciado = false;
  try {
    await db.query('BEGIN'); iniciado = true;
    const resultado = await op(db);
    await db.query('COMMIT'); iniciado = false;
    res.status(success).json(resultado);
  } catch (error) {
    if (iniciado) await db.query('ROLLBACK').catch(() => {});
    console.error('[Reservas PostgreSQL]', error.message);
    res.status(error.status || 500).json({error: error.status ? error.message : 'No se pudo completar la operación PostgreSQL.'});
  } finally { db.release(); }
}
router.use(...personal);
router.get('/', async (req, res) => {
  try {
    const tipo = ['Fiado', 'Apartado'].includes(req.query.tipo) ? req.query.tipo : null;
    const result = await pool.query(`SELECT * FROM reservas_pg
      WHERE ($1::text IS NULL OR tipo=$1) ORDER BY creado_en DESC LIMIT 200`, [tipo]);
    res.json(result.rows);
  } catch (error) { console.error('[Reservas PG lista]', error.message); res.status(500).json({ error: 'Error al consultar reservas.' }); }
});
router.get('/:id', async (req, res) => {
  if (!/^\d+$/.test(req.params.id)) return res.status(400).json({error:'ID inválido.'});
  try {
    const r = await pool.query('SELECT * FROM reservas_pg WHERE id=$1', [req.params.id]);
    if (!r.rowCount) return res.status(404).json({error:'Solicitud no encontrada.'});
    const detalles = await servicio.obtenerDetalles(pool, req.params.id);
    res.json({ reserva:r.rows[0], detalles });
  } catch (error) { console.error('[Reserva PG detalle]', error.message); res.status(500).json({error:'No se pudo consultar la reserva.'}); }
});
router.post('/', habilitado, (req,res) => ejecutarTransaccion(req,res,db=>servicio.crear(db,req.body,req.user.uid),201));
router.patch('/:id/preparar', habilitado, (req,res) => ejecutarTransaccion(req,res,db=>servicio.preparar(db,req.params.id,req.user.uid)));
router.patch('/:id/entregar', habilitado, (req,res) => ejecutarTransaccion(req,res,db=>servicio.entregar(db,req.params.id,req.body,req.user.uid)));
router.patch('/:id/cancelar', habilitado, (req,res) => ejecutarTransaccion(req,res,db=>servicio.cancelar(db,req.params.id,req.user.uid)));
router.patch('/:id/liquidar', habilitado, (req,res) => ejecutarTransaccion(req,res,db=>servicio.liquidar(db,req.params.id,req.body)));
module.exports = router;
