// Auditoría de solo lectura: compara los productos operativos de MongoDB con
// los productos correspondientes de PostgreSQL antes de habilitar ventas.
// Ejecutar: node scripts/auditar_migracion_postgres.js
require('dotenv').config();
require('node:dns').setServers(['1.1.1.1', '8.8.8.8']);
const mongoose = require('mongoose');
const Product = require('../models/Product');
const pool = require('../config/postgres');
const numero = x => Number(x?.toString?.() ?? x ?? 0);
const similar = (a,b) => Math.abs(a-b) < 0.0001;

async function main() {
  if (!process.env.MONGO_URI) throw Error('Falta MONGO_URI en .env');
  await mongoose.connect(process.env.MONGO_URI);
  const lista = await Product.find().lean();
  const tabla = await pool.query(`
    SELECT p.id, p.codigo_barras, p.nombre, p.precio_venta, p.existencias,
           COALESCE(p.reservado, 0) AS reservado,
           m.mongo_id
      FROM productos p
      LEFT JOIN mapa_productos_mongo_pg m ON m.pg_id=p.id
      ORDER BY p.id`);
  const porMongo = new Map(tabla.rows.filter(x=>x.mongo_id).map(x=>[x.mongo_id,x]));
  const diferencias = [];
  for (const m of lista) {
    const p = porMongo.get(String(m._id));
    if (!p) { diferencias.push({mongo_id:String(m._id), producto:m.name, problema:'SIN_MAPEO'}); continue; }
    const alertas = [];
    if (!similar(numero(m.stock),numero(p.existencias))) alertas.push('EXISTENCIAS');
    if (!similar(numero(m.sale_price),numero(p.precio_venta))) alertas.push('PRECIO');
    if (!similar(numero(m.reserved_stock),numero(p.reservado))) alertas.push('RESERVAS');
    if (alertas.length) diferencias.push({mongo_id:String(m._id),pg_id:p.id,
      producto:m.name,problema:alertas.join(','),
      mongo:{stock:numero(m.stock),reservado:numero(m.reserved_stock),precio:numero(m.sale_price)},
      postgres:{stock:numero(p.existencias),reservado:numero(p.reservado),precio:numero(p.precio_venta)}});
  }
  const reporte = {
    modo:'SOLO_LECTURA',
    productosMongo:lista.length,
    productosPostgres:tabla.rows.length,
    productosMapeados:porMongo.size,
    productosSinMapeo:lista.filter(x=>!porMongo.has(String(x._id))).length,
    inconsistencias:diferencias.length,
    detalles:diferencias.slice(0,40),
    ventasPostgresHabilitadas:false
  };
  console.log(JSON.stringify(reporte,null,2));
  console.log('\nNingun registro fue modificado. Las ventas siguen operando con MongoDB.');
  if (diferencias.length) process.exitCode=2;
}
main().catch(e=>{console.error('Auditoria fallo:',e.message);process.exitCode=1})
  .finally(async()=>{await mongoose.disconnect().catch(()=>{}); await pool.end().catch(()=>{});});
