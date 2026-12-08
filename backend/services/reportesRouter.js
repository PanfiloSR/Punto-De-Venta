'use strict';
const express=require('express');const permitirRoles=require('../middleware/permitirRoles');const Sale=require('../models/Sale');const Product=require('../models/Product');const User=require('../models/User');const {fechas,preparar}=require('./reporteVentas');const {crearExcel}=require('./reporteExcel');
module.exports=function reportesRouter(pool=null){
 const router=express.Router();router.use(...permitirRoles('Administrador','Superadministrador','Consultor'));
 async function generar(req){
  const {periodo,inicio,fin}=fechas(req.query);
  const [mongo,pgResult]=await Promise.all([Sale.find({createdAt:{$gte:inicio,$lt:fin}}).lean(),pool?pool.query(`SELECT v.id,v.request_id,v.usuario_firebase,v.cliente,v.origen,v.tipo_pago,v.estatus,v.total,v.creado_en,COALESCE(json_agg(json_build_object('id','pg:'||d.producto_id::text,'nombre',p.nombre,'cantidad',d.cantidad,'importe',d.subtotal,'costo',p.precio_compra)) FILTER(WHERE d.id IS NOT NULL),'[]'::json) AS items FROM ventas_pg v LEFT JOIN venta_detalles_pg d ON d.venta_id=v.id LEFT JOIN productos p ON p.id=d.producto_id WHERE v.creado_en >= $1 AND v.creado_en < $2 GROUP BY v.id`,[inicio,fin]):Promise.resolve({rows:[]})]);
  const pg=pgResult.rows;
  const ids=[...new Set(mongo.flatMap(v=>(v.items||[]).map(i=>String(i.product_id))))].filter(id=>/^[0-9a-f]{24}$/i.test(id));
  const uids=[...new Set([...mongo.map(v=>v.user_id),...pg.map(v=>v.usuario_firebase)].filter(Boolean))];
  const [productos,perfiles]=await Promise.all([Product.find({_id:{$in:ids}}).select('purchase_price').lean(),User.find({firebase_uid:{$in:uids}}).select('firebase_uid name').lean()]);
  return preparar({mongo,pg,periodo,inicio,fin,costos:new Map(productos.map(p=>[String(p._id),p.purchase_price?.toString()])),usuarios:new Map(perfiles.map(u=>[u.firebase_uid,u.name]))});
 }
 function error(res,e){console.error('[Reportes]',e.message);res.status(e.http||500).json({error:e.http?e.message:'No se pudo generar el reporte.'});}
 router.get('/',async(req,res)=>{try{res.json(await generar(req));}catch(e){error(res,e);}});
 router.get('/excel',async(req,res)=>{try{const d=await generar(req);const bytes=await crearExcel(d);res.setHeader('Content-Type','application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');res.setHeader('Content-Disposition',`attachment; filename="ventas_${d.periodo}_${d.desde.slice(0,10)}.xlsx"`);res.setHeader('Cache-Control','no-store');res.send(bytes);}catch(e){error(res,e);}});
 return router;
};
