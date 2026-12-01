'use strict';
const express=require('express');const router=express.Router();const A=require('../services/pgAdaptador');
const Sale=require('../models/Sale');
const permiso=require('../middleware/permitirRoles');
const categorias=async()=>{const r=await A.pool.query(`SELECT c.id,c.nombre FROM categorias c WHERE EXISTS (SELECT 1 FROM productos p WHERE p.categoria_id=c.id AND p.activo=TRUE) ORDER BY c.nombre`);return r.rows.map(x=>({id:Number(x.id),nombre:x.nombre}));};
router.get('/categorias',async(req,res)=>{try{res.json(await categorias());}catch(e){A.error(res,e);}});
router.get('/catalogo',async(req,res)=>{try{
 const rows=await A.productos((...args)=>A.pool.query(...args),{q:req.query.q,cat:req.query.categoria});
 const cats=await categorias();const labels=new Map(cats.map(x=>[x.id,x.nombre]));
 res.json(rows.map(p=>({...A.publico(p),categoria:labels.get(Number(p.categoria_id))||'Otros'})));
}catch(e){A.error(res,e);}});
router.get('/producto/:id',async(req,res)=>{try{
 const row=await A.productoPorId(A.pool,req.params.id);res.json(A.publico(row));
}catch(e){A.error(res,e);}});
router.get('/destacados',async(req,res)=>{try{
 const r=await A.pool.query(`SELECT p.*,COALESCE(m.nombre,'')marca,COALESCE(SUM(d.cantidad),0)vendidos FROM productos p LEFT JOIN marcas m ON m.id=p.marca_id LEFT JOIN venta_detalles_pg d ON d.producto_id=p.id WHERE p.activo=TRUE GROUP BY p.id,m.nombre ORDER BY vendidos DESC,p.nombre LIMIT 8`);
 res.json({titulo:'Más vendidos',productos:r.rows.filter(x=>Number(x.vendidos)>0).map(A.publico)});
}catch(e){A.error(res,e);}});
module.exports=router;
