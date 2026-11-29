'use strict';
// Prueba la lógica real del servicio PG, pero revierte TODOS sus cambios.
require('dotenv').config();
const crypto = require('crypto');
const pool = require('../config/postgres');
const svc = require('../services/reservasPgService');

(async () => {
  const db = await pool.connect();
  let started = false;
  try {
    await db.query('BEGIN'); started = true;
    const result = await db.query(`SELECT id,nombre,existencias,reservado,precio_venta
      FROM productos WHERE activo=TRUE AND unidad_codigo='pza'
      AND existencias-reservado >= 2 ORDER BY id LIMIT 1 FOR UPDATE`);
    if (!result.rowCount) throw new Error('No hay un producto en piezas con al menos 2 unidades libres.');
    const p = result.rows[0];
    const original = {stock: Number(p.existencias), reservado: Number(p.reservado)};
    const token = crypto.randomUUID();
    const uid = 'PRUEBA_ROLLBACK';
    const apartado = await svc.crear(db, {referencia_origen:`TEST-APARTADO-${token}`,tipo:'Apartado',cliente_nombre:'Prueba',items:[{producto_id:p.id,cantidad:1}]}, uid);
    await svc.preparar(db, apartado.reserva.id, uid);
    let s = await db.query('SELECT existencias,reservado FROM productos WHERE id=$1',[p.id]);
    if (+s.rows[0].reservado !== original.reservado+1 || +s.rows[0].existencias !== original.stock) throw new Error('Reserva de apartado no incrementó correctamente.');
    await svc.cancelar(db, apartado.reserva.id, uid);
    s = await db.query('SELECT existencias,reservado FROM productos WHERE id=$1',[p.id]);
    if (+s.rows[0].reservado !== original.reservado) throw new Error('Cancelar no liberó las unidades.');

    const fiado = await svc.crear(db,{referencia_origen:`TEST-FIADO-${token}`,tipo:'Fiado',cliente_nombre:'Prueba',items:[{producto_id:p.id,cantidad:1}]},uid);
    await svc.preparar(db, fiado.reserva.id, uid);
    await svc.entregar(db, fiado.reserva.id, {tipoPago:'Efectivo'}, uid);
    s = await db.query('SELECT existencias,reservado FROM productos WHERE id=$1',[p.id]);
    if (+s.rows[0].existencias !== original.stock-1 || +s.rows[0].reservado !== original.reservado) throw new Error('La entrega no descontó exactamente una unidad.');
    const salida = await svc.liquidar(db, fiado.reserva.id, {tipoPago:'Efectivo',montoRecibido:Number(fiado.reserva.total)});
    s = await db.query('SELECT existencias,reservado FROM productos WHERE id=$1',[p.id]);
    if (+s.rows[0].existencias !== original.stock-1 || +s.rows[0].reservado !== original.reservado) throw new Error('El cobro descontó stock nuevamente.');
    console.log(JSON.stringify({modo:'PRUEBA_TRANSACCIONAL',producto:p.nombre,antes:original,
      apartado:'Preparar y cancelar correcto',fiado:'Preparar, entregar y liquidar correcto',
      ventaGenerada:salida.venta.id,stockDentroTransaccion:+s.rows[0].existencias},null,2));
  } catch (e) {
    console.error('ERROR EN PRUEBA:', e.message); process.exitCode = 1;
  } finally {
    if (started) await db.query('ROLLBACK').catch(e=>console.error('ROLLBACK ERROR',e.message));
    console.log('ROLLBACK ejecutado: la prueba no guardó productos, reservas, ventas ni movimientos.');
    db.release(); await pool.end();
  }
})();
