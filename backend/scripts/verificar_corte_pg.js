'use strict';
// Lectura solamente; nunca cambia productos, ventas ni reservas.
require('dotenv').config({quiet:true});
require('node:dns').setServers(['1.1.1.1','8.8.8.8']);
const mongoose=require('mongoose');const pool=require('../config/postgres');
const Solicitud=require('../models/Solicitud');
async function main(){
 if(!process.env.MONGO_URI)throw new Error('Falta MONGO_URI.');
 await mongoose.connect(process.env.MONGO_URI);
 const [pg,abiertas]=await Promise.all([
   pool.query(`SELECT (SELECT COUNT(*) FROM productos WHERE activo) AS productos,
    (SELECT COUNT(*) FROM mapa_productos_mongo_pg) AS mapeados,
    (SELECT COUNT(*) FROM reservas_pg) AS reservas,
    (SELECT COUNT(*) FROM ventas_pg) AS ventas`),
   Solicitud.find({estatus:{$in:['Pendiente','Preparado','Aprobado','Entregado']}}).select('_id estatus').lean()
 ]);
 const refs=abiertas.map(s=>`MONGO:${s._id}`);
 const r=refs.length?await pool.query('SELECT referencia_origen FROM reservas_pg WHERE referencia_origen=ANY($1::varchar[])',[refs]):{rows:[]};
 const found=new Set(r.rows.map(x=>x.referencia_origen));
 const sinCopiar=refs.filter(s=>!found.has(s));
 const noPendientes=abiertas.filter(s=>s.estatus!=='Pendiente');
 const datos={postgres:pg.rows[0],solicitudesMongoAbiertas:abiertas.length,solicitudesNoMigradas:sinCopiar,solicitudesMongoNoPendientes:noPendientes.map(x=>String(x._id))};
 console.log(JSON.stringify(datos,null,2));
 if(sinCopiar.length||noPendientes.length)throw new Error('CORTE BLOQUEADO: hay solicitudes que requieren conciliación manual.');
 if(Number(pg.rows[0].productos)<220)throw new Error('CORTE BLOQUEADO: faltan productos en PostgreSQL.');
 console.log('CORTE VALIDADO: no se detectaron solicitudes abiertas sin migrar. Mantén desactivadas las ventas durante el cambio.');
}
main().catch(e=>{console.error('ERROR:',e.message);process.exitCode=1;}).finally(async()=>{await mongoose.disconnect().catch(()=>{});await pool.end().catch(()=>{});});
