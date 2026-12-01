'use strict';
// Prueba sin persistencia. Hace un descuento y lo revierte con ROLLBACK.
require('dotenv').config();
const pool = require('../config/postgres');
async function main() {
  const cx = await pool.connect();
  try {
    await cx.query('BEGIN');
    const r = await cx.query(`SELECT id,nombre,existencias,reservado
      FROM productos WHERE activo=TRUE AND existencias-reservado>=1
      ORDER BY id LIMIT 1 FOR UPDATE`);
    if (!r.rowCount) throw new Error('No hay ningún producto disponible para probar.');
    const p = r.rows[0];
    const upd = await cx.query(`UPDATE productos SET existencias=existencias-1
      WHERE id=$1 AND existencias-reservado>=1 RETURNING existencias`, [p.id]);
    if (!upd.rowCount) throw new Error('Falló el control de existencias.');
    console.log(JSON.stringify({prueba:'DESCUENTO_TEMPORAL', producto:p.nombre, id:p.id,
      existenciasAntes:p.existencias, durante:upd.rows[0].existencias}, null, 2));
  } finally {
    await cx.query('ROLLBACK');
    cx.release();
  }
  console.log('ROLLBACK completado: el descuento temporal NO se guardó.');
}
main().catch(e=>{console.error(e.message);process.exitCode=1}).finally(()=>pool.end());
