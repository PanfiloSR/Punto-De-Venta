'use strict';
// Copia solicitudes PENDIENTES de MongoDB a PostgreSQL SIN modificar MongoDB ni stock.
// Por defecto: lectura/simulacion. --apply: insercion idempotente en PG.
// Es obligatorio detener temporalmente TODAS las operaciones que escriben ventas/solicitudes.
require('dotenv').config({quiet:true});
require('node:dns').setServers(['1.1.1.1', '8.8.8.8']);
const mongoose = require('mongoose');
const pool = require('../config/postgres');
const Solicitud = require('../models/Solicitud');

const apply = process.argv.includes('--apply');
const asNumber = (v) => Number(v?.toString?.() ?? v);
const near = (a, b) => Math.abs(a-b) <= 0.011;
function fail(msg) { throw new Error(msg); }
const money = v => {const x=asNumber(v);if(!Number.isFinite(x)||x<0||!near(x,Math.round(x*100)/100)) fail('Importe invalido.');return x.toFixed(2);};
const quantity = v => {const x=asNumber(v);if(!Number.isFinite(x)||x<=0||x>10000||Math.abs(x*1000-Math.round(x*1000))>1e-6) fail('Cantidad invalida.');return x.toFixed(3);};

async function main(){
 if(!process.env.MONGO_URI) fail('Falta MONGO_URI.');
 if(apply && (process.env.PG_OPERACIONES_HABILITADAS==='true'||process.env.PG_RESERVAS_HABILITADAS==='true')) fail('Desactiva operaciones PostgreSQL antes de migrar.');
 await mongoose.connect(process.env.MONGO_URI);
 const abiertos = await Solicitud.find({estatus:{$in:['Pendiente','Preparado','Aprobado','Entregado']}}).lean();
 const noPendientes = abiertos.filter(s=>s.estatus!=='Pendiente');
 if(noPendientes.length) fail(`Hay ${noPendientes.length} solicitudes abiertas no Pendientes; requiere migracion manual para reservas y/o entregas.`);
 const mongoIds = [...new Set(abiertos.flatMap(s=>(s.items||[]).map(i=>String(i.product_id))))];
 const maps = mongoIds.length ? await pool.query(`SELECT mongo_id,pg_id FROM mapa_productos_mongo_pg WHERE mongo_id = ANY($1::varchar[])`,[mongoIds]) : {rows:[]};
 const mapa = new Map(maps.rows.map(x=>[x.mongo_id,String(x.pg_id)]));
 const pendientes = [];
 for (const s of abiertos){
  if(!['Fiado','Apartado'].includes(s.tipo)) fail(`Tipo no soportado: ${s._id}`);
  if(!Array.isArray(s.items)||!s.items.length) fail(`Sin productos: ${s._id}`);
  const items = new Map();
  let calculado = 0;
  for (const item of s.items){
   const pgId = mapa.get(String(item.product_id));
   if(!pgId) fail(`Producto sin mapeo en solicitud ${s._id}: ${item.product_id}`);
   const cantidad=quantity(item.quantity), precio=money(item.price), subtotal=money(item.subtotal);
   if(!near(Number(subtotal),Math.round(Number(cantidad)*Number(precio)*100)/100)) fail(`Subtotal no coincide en solicitud ${s._id}`);
   if(items.has(pgId)) fail(`Producto repetido en solicitud ${s._id}; requiere consolidacion manual.`);
   items.set(pgId,{pgId,cantidad,precio,subtotal});
   calculado += Number(subtotal);
  }
  const total=money(s.total);
  if(!near(Number(total),Math.round(calculado*100)/100)) fail(`Total no coincide en solicitud ${s._id}`);
  pendientes.push({mongoId:String(s._id),referencia:`MONGO:${s._id}`,tipo:s.tipo,
   uid:String(s.client_uid||'').slice(0,150),cliente:String(s.client_name||'Publico General').slice(0,150),
   vendedor:String(s.vendedor_uid||'migracion').slice(0,150),nota:String(s.nota||'').slice(0,300),
   total,createdAt:s.createdAt,items:[...items.values()]});
 }
 const resumen={modo:apply?'APLICAR':'SIMULACION',solicitudesAbiertas:abiertos.length,solicitudesPendientes:pendientes.length,items:pendientes.reduce((a,s)=>a+s.items.length,0),insertadas:0,yaExistentes:0,referencias:pendientes.map(s=>s.referencia)};
 if(!apply){console.log(JSON.stringify(resumen,null,2));console.log('Solo lectura. Para copiar, detener primero operaciones de ventas y usar --apply.');return;}
 const db=await pool.connect();
 try{
  await db.query('BEGIN');
  // Evitar ejecuciones de esta importacion simultaneas.
  await db.query('SELECT pg_advisory_xact_lock(87211021)');
  for (const s of pendientes){
   const previo=await db.query('SELECT id,tipo,estatus,total FROM reservas_pg WHERE referencia_origen=$1 FOR UPDATE',[s.referencia]);
   if(previo.rowCount){
    const p=previo.rows[0];
    if(p.tipo!==s.tipo || p.estatus!=='Pendiente' || !near(Number(p.total),Number(s.total))) fail(`La reserva ${s.referencia} ya existe pero sus datos cambiaron. No sobrescribir.`);
    const d=await db.query('SELECT producto_id,cantidad,precio_unitario,subtotal FROM reserva_detalles_pg WHERE reserva_id=$1',[p.id]);
    if(d.rowCount!==s.items.length) fail(`Detalles de ${s.referencia} distintos a la fuente.`);
    for(const i of s.items){const x=d.rows.find(r=>String(r.producto_id)===i.pgId);if(!x||!near(Number(x.cantidad),Number(i.cantidad))||!near(Number(x.precio_unitario),Number(i.precio))||!near(Number(x.subtotal),Number(i.subtotal))) fail(`Detalle de ${s.referencia} no coincide.`);}
    resumen.yaExistentes++;continue;
   }
   const ids=s.items.map(i=>i.pgId);
   const inv=await db.query('SELECT id FROM productos WHERE id=ANY($1::bigint[]) ORDER BY id FOR SHARE',[ids]);
   if(inv.rowCount!==ids.length) fail(`Productos ausentes de PostgreSQL en ${s.referencia}.`);
   const ins=await db.query(`INSERT INTO reservas_pg (referencia_origen,tipo,estatus,cliente_uid,cliente_nombre,usuario_firebase,total,nota,creado_en)
    VALUES($1,$2,'Pendiente',$3,$4,$5,$6,$7,$8) RETURNING id`,
    [s.referencia,s.tipo,s.uid||null,s.cliente||'Publico General',s.vendedor,s.total,s.nota,s.createdAt||new Date()]);
   for (const i of s.items){await db.query(`INSERT INTO reserva_detalles_pg (reserva_id,producto_id,cantidad,precio_unitario,subtotal)
    VALUES($1,$2,$3,$4,$5)`,[ins.rows[0].id,i.pgId,i.cantidad,i.precio,i.subtotal]);}
   resumen.insertadas++;
  }
  await db.query('COMMIT');
  console.log(JSON.stringify(resumen,null,2));
  console.log('Copia de solicitudes PENDIENTES completada. NO se altero MongoDB ni el inventario. Ventas PG siguen desactivadas.');
 }catch(e){await db.query('ROLLBACK').catch(()=>{});throw e;}
 finally{db.release();}
}
main().catch(e=>{console.error('MIGRACION DETENIDA:',e.message);process.exitCode=1;}).finally(async()=>{await mongoose.disconnect().catch(()=>{});await pool.end().catch(()=>{});});
