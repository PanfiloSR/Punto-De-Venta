// Verificación de lectura compatible; no altera bases de datos.
require('dotenv').config({quiet:true});
require('node:dns').setServers(['1.1.1.1','8.8.8.8']);
const mongoose = require('mongoose');
const pool = require('../config/postgres');
const Sale = require('../models/Sale');
const Solicitud = require('../models/Solicitud');
(async()=>{
  await mongoose.connect(process.env.MONGO_URI);
  const [pg,mongoVentas,pendientes] = await Promise.all([
    pool.query(`SELECT (SELECT count(*)::integer FROM productos) productos,
      (SELECT count(*)::integer FROM mapa_productos_mongo_pg) mapeados,
      (SELECT count(*)::integer FROM ventas_pg) ventas,
      (SELECT count(*)::integer FROM reservas_pg) reservas`),
    Sale.countDocuments(),
    Solicitud.countDocuments({estatus:{$in:['Pendiente','Preparado','Entregado','Aprobado']}})
  ]);
  const resultado={postgres:pg.rows[0],mongo:{ventasHistoricas:mongoVentas,solicitudesAbiertas:pendientes},
    ventasPgActivadas:process.env.PG_OPERACIONES_HABILITADAS==='true',
    reservasPgActivadas:process.env.PG_RESERVAS_HABILITADAS==='true'};
  console.log(JSON.stringify(resultado,null,2));
  if (resultado.ventasPgActivadas||resultado.reservasPgActivadas) {
    console.warn('ADVERTENCIA: las escrituras PG están activadas, pero el corte Flutter no está terminado.');
  }
  if (resultado.postgres.productos < 220 || resultado.postgres.mapeados < 20) process.exitCode=2;
})().catch(e=>{ console.error('Error:',e.message);process.exitCode=1; })
  .finally(async()=>{await mongoose.disconnect().catch(()=>{});await pool.end().catch(()=>{});});
