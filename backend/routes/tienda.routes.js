const express=require('express');
const Product=require('../models/Product');
const Sale=require('../models/Sale');
const router=express.Router();
const cats=['Otros','Abarrotes','Bebidas','Lácteos','Botanas y galletas','Limpieza e higiene','Enlatados y salsas'];
const decimal=v=>Number(v?.toString?.()??v??0);
const publico=p=>({id:String(p._id),name:p.name,brand:p.brand??'',description:p.description??'',
  image:p.image??'',bar_code:p.bar_code??'',category_id:Number(p.category_id??1),categoria:cats[Number(p.category_id??1)-1]||'Otros',
  sale_price:decimal(p.sale_price),stock:Math.max(0,decimal(p.stock)-decimal(p.reserved_stock)),stock_fisico:decimal(p.stock),unit:p.unit??'pza',is_fractional:!!p.is_fractional,
  disponible:decimal(p.stock)-decimal(p.reserved_stock)>0});
const campos='name brand description image bar_code category_id sale_price stock reserved_stock unit is_fractional';
const escapar=s=>s.replace(/[.*+?^${}()|[\]\\]/g,'\\$&');
router.get('/categorias',(req,res)=>res.json(cats.map((nombre,i)=>({id:i+1,nombre}))));
router.get('/catalogo',async(req,res)=>{
 try{
  const q=String(req.query.q||'').trim().slice(0,80);
  const categoria=Number(req.query.categoria);
  const filtro={};
  if(req.query.categoria!==undefined&&Number.isInteger(categoria)&&categoria>=1&&categoria<=7)filtro.category_id=categoria;
  if(q)filtro.$or=[{name:{$regex:escapar(q),$options:'i'}},{brand:{$regex:escapar(q),$options:'i'}}];
  const p=await Product.find(filtro).select(campos).sort({name:1}).limit(200).lean();
  res.json(p.map(publico));
 }catch(e){console.error('[Tienda]',e.message);res.status(500).json({error:'No se pudo consultar el catálogo.'});}
});
// Más vendidos: conteo real de unidades de ventas registradas. Si no hay datos, no se inventa ranking.
router.get('/destacados',async(req,res)=>{
 try{
  const ventas=await Sale.find({estatus:{$in:['Pagado','Fiado','Apartado']}}).select('items').lean();
  const counts=new Map();
  for(const v of ventas)for(const x of v.items||[])counts.set(String(x.product_id),(counts.get(String(x.product_id))||0)+Number(x.quantity||0));
  const ids=[...counts].sort((a,b)=>b[1]-a[1]).slice(0,8).map(x=>x[0]);
  if(!ids.length)return res.json({titulo:'Más vendidos',productos:[]});
  const p=await Product.find({_id:{$in:ids}}).select(campos).lean();
  const m=new Map(p.map(x=>[String(x._id),publico(x)]));
  res.json({titulo:'Más vendidos',productos:ids.map(id=>m.get(id)).filter(Boolean)});
 }catch(e){console.error('[Tienda] Destacados',e.message);res.status(500).json({error:'No fue posible consultar destacados.'});}
});
router.get('/producto/:id',async(req,res)=>{
 try{const p=await Product.findById(req.params.id).select(campos).lean();return p?res.json(publico(p)):res.status(404).json({error:'Producto no encontrado.'});}
 catch(e){res.status(400).json({error:'Producto no válido.'});}
});
module.exports=router;
