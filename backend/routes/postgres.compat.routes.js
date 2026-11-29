"use strict";
// Lecturas PostgreSQL compatibles con el formato de Flutter.
// Ninguna operación aquí crea ventas, cobra o modifica existencias.
const express = require('express');
const router = express.Router();
const pool = require('../config/postgres');
const Sale = require('../models/Sale');
const permitirRoles = require('../middleware/permitirRoles');
const lectura = permitirRoles('Administrador','Superadministrador','Vendedor','Empleado','Consultor');
const personal = permitirRoles('Administrador','Superadministrador','Vendedor','Empleado');
const n = value => Number(value ?? 0);

// Vista normalizada: permite inspeccionar los 220 productos SIN ofrecerlos
// a la caja MongoDB. Los identificadores pg:N nunca son ObjectId.
router.get('/productos', ...lectura, async (_req, res) => {
  try {
    const { rows } = await pool.query(`
      SELECT p.id, p.nombre, p.codigo_barras, p.descripcion, p.imagen_url,
             p.precio_venta, p.precio_compra, p.existencias, p.reservado,
             p.stock_minimo, p.unidad_codigo, p.categoria_id,
             COALESCE(m.nombre,'') AS marca
      FROM productos p LEFT JOIN marcas m ON m.id=p.marca_id
      WHERE p.activo = TRUE ORDER BY p.nombre LIMIT 1000`);
    const productos = rows.map(p => ({
      _id: `pg:${p.id}`, postgres_id: Number(p.id), fuente: 'PostgreSQL',
      solo_consulta: true, name:p.nombre, brand:p.marca, description:p.descripcion || '',
      bar_code:p.codigo_barras, image:p.imagen_url || '',
      category_id:p.categoria_id, unit:p.unidad_codigo,
      is_fractional:p.unidad_codigo !== 'pza',
      sale_price:n(p.precio_venta), purchase_price:n(p.precio_compra),
      stock:n(p.existencias), reserved_stock:n(p.reservado), min_stock:n(p.stock_minimo)
    }));
    res.json({total:productos.length, productos,
      advertencia:'SOLO CONSULTA: no enviar ID pg:N a las rutas de ventas MongoDB.'});
  } catch(e) { console.error('[PG compat productos]',e.message); res.status(500).json({error:'No se pudo consultar el catálogo PostgreSQL.'}); }
});

// Historia conjunta: ventas antiguas Mongo + ventas nuevas PostgreSQL.
// Se deduplican por request_id cuando existe y nunca se fusionan importes.
router.get('/historial', ...personal, async (_req, res) => {
  try {
    const [mongo, pg] = await Promise.all([
      Sale.find().sort({createdAt:-1}).limit(2000).lean(),
      pool.query(`SELECT v.*, COALESCE(json_agg(json_build_object(
        'product_id','pg:' || d.producto_id::text,
        'name',p.nombre,'price',d.precio_unitario,
        'quantity',d.cantidad,'total',d.subtotal
        )) FILTER (WHERE d.id IS NOT NULL), '[]'::json) AS items
        FROM ventas_pg v
        LEFT JOIN venta_detalles_pg d ON d.venta_id=v.id
        LEFT JOIN productos p ON p.id=d.producto_id
        GROUP BY v.id ORDER BY v.creado_en DESC LIMIT 2000`)
    ]);
    const clavesMongo = new Set(mongo.map(v=>v.request_id).filter(Boolean));
    const nuevas = pg.rows.filter(v=>!clavesMongo.has(v.request_id)).map(v=>({
      _id:`pg:${v.id}`, postgres_id:Number(v.id), fuente:'PostgreSQL',
      solo_consulta:true, request_id:v.request_id, user_id:v.usuario_firebase,
      cliente:v.cliente, origen:v.origen, tipoPago:v.tipo_pago,
      estatus:v.estatus, total:n(v.total),
      createdAt:v.creado_en, fechaPago:v.pagado_en,
      items:(v.items||[]).map(d=>({
        product_id:d.product_id, name:d.name, price:n(d.price),
        quantity:n(d.quantity), total:n(d.total)
      }))
    }));
    res.json([...mongo,...nuevas].sort((a,b)=>
      new Date(b.createdAt||0).getTime()-new Date(a.createdAt||0).getTime()));
  } catch(e) {console.error('[PG compat historial]',e.message); res.status(500).json({error:'No se pudo obtener el historial combinado.'});}
});

// Estado del corte, únicamente lectura para administradores.
router.get('/estado', ...permitirRoles('Administrador','Superadministrador'), async (_req,res)=>{
  try {
    const [totales, mongoVentas, mongoSolicitudes] = await Promise.all([
      pool.query(`SELECT
       (SELECT count(*)::integer FROM productos) AS productos,
       (SELECT count(*)::integer FROM mapa_productos_mongo_pg) AS mapeados,
       (SELECT count(*)::integer FROM ventas_pg) AS ventas,
       (SELECT count(*)::integer FROM reservas_pg) AS reservas`),
      Sale.countDocuments(),
      require('../models/Solicitud').countDocuments({estatus:{$in:['Pendiente','Preparado','Entregado','Aprobado']}})
    ]);
    res.json({postgres:totales.rows[0],mongo:{ventasHistoricas:mongoVentas,solicitudesAbiertas:mongoSolicitudes},
      ventasPostgresHabilitadas:process.env.PG_OPERACIONES_HABILITADAS==='true',
      reservasPostgresHabilitadas:process.env.PG_RESERVAS_HABILITADAS==='true',
      corteDefinitivo:false});
  }catch(e){console.error('[PG compat estado]',e.message);res.status(500).json({error:'No se pudo comprobar estado de migración.'});}
});
module.exports=router;
