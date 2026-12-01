'use strict';
// Auditoría de precorte MongoDB -> PostgreSQL. SOLO LECTURA.
// Ejecutar desde backend: node scripts/precorte_operaciones_pg.js
require('dotenv').config();
require('node:dns').setServers(['1.1.1.1', '8.8.8.8']);
const mongoose = require('mongoose');
const pool = require('../config/postgres');
const Product = require('../models/Product');
const Solicitud = require('../models/Solicitud');
const Sale = require('../models/Sale');
const n = v => Number(v?.toString?.() ?? v ?? 0);
const closeEnough = (a,b) => Math.abs(a-b) < 0.0001;
async function main() {
  if (!process.env.MONGO_URI) throw new Error('MONGO_URI no está configurada.');
  await mongoose.connect(process.env.MONGO_URI);
  const [mongoProducts, pendientes, mongoSales, pgInventory, pgOrders, mapRows] = await Promise.all([
    Product.find().select('_id name stock reserved_stock sale_price').lean(),
    Solicitud.find({estatus:{$in:['Pendiente','Preparado','Aprobado','Entregado']}}).lean(),
    Sale.countDocuments(),
    pool.query('SELECT id,nombre,existencias,reservado,precio_venta FROM productos'),
    pool.query('SELECT (SELECT COUNT(*) FROM ventas_pg) AS ventas, (SELECT COUNT(*) FROM reservas_pg) AS reservas'),
    pool.query('SELECT mongo_id, pg_id FROM mapa_productos_mongo_pg')
  ]);
  const mapped = new Map(mapRows.rows.map(r=>[String(r.mongo_id),String(r.pg_id)]));
  const inventory = new Map(pgInventory.rows.map(r=>[String(r.id),r]));
  const issues = [];
  for (const p of mongoProducts) {
    const pgId = mapped.get(String(p._id));
    const q = inventory.get(pgId);
    if (!q) {issues.push({tipo:'PRODUCTO_SIN_MAPEO',mongo_id:String(p._id),nombre:p.name});continue;}
    const dif = {};
    for (const [key, mongoVal, pgVal] of [['stock',p.stock,q.existencias],['reservado',p.reserved_stock,q.reservado],['precio',p.sale_price,q.precio_venta]]) {
      if (!closeEnough(n(mongoVal),n(pgVal))) dif[key] = {mongo:n(mongoVal),postgres:n(pgVal)};
    }
    if (Object.keys(dif).length) issues.push({tipo:'DIFERENCIA_INVENTARIO',mongo_id:String(p._id),pg_id:pgId,nombre:p.name,diferencias:dif});
  }
  const counts = {};
  let solicitudesSinMapeo = 0;
  const ejemplosSolicitudes = [];
  for (const s of pendientes) {
    counts[s.estatus] = (counts[s.estatus] || 0) + 1;
    const sinMapeo = (s.items||[]).filter(i=>!mapped.has(String(i.product_id)));
    if (sinMapeo.length) solicitudesSinMapeo++;
    if (ejemplosSolicitudes.length < 15) ejemplosSolicitudes.push({id:String(s._id),tipo:s.tipo,estatus:s.estatus,articulos:s.items?.length||0,sinMapeo:sinMapeo.length});
  }
  const reporte = {
    modo:'SOLO_LECTURA',
    postgres:{productos:pgInventory.rowCount,ventas:Number(pgOrders.rows[0].ventas),reservas:Number(pgOrders.rows[0].reservas)},
    mongo:{productos:mongoProducts.length,ventasHistoricas:mongoSales,solicitudesAbiertas:pendientes.length,solicitudesPorEstado:counts},
    productosMapeados:mapped.size,
    diferenciasInventario:issues.length,
    ejemplosDiferencias:issues.slice(0,20),
    solicitudesAbiertasSinMapeo:solicitudesSinMapeo,
    ejemplosSolicitudes,
    recomendadoActivarVentasPG:false,
    motivos:['Las solicitudes abiertas deben migrarse manteniendo sus reservas y estados.','No se deben activar simultaneamente rutas MongoDB y PostgreSQL que descuenten stock.','El frontend y las rutas antiguas aun usan IDs MongoDB.']
  };
  console.log(JSON.stringify(reporte,null,2));
  console.log('\nPRECORTE SOLO LECTURA: ninguna base fue modificada.');
  if (issues.length || solicitudesSinMapeo) process.exitCode = 2;
}
main().catch(e=>{console.error('Error en precorte:',e.message);process.exitCode=1;})
.finally(async()=>{await mongoose.disconnect().catch(()=>{});await pool.end().catch(()=>{});});
