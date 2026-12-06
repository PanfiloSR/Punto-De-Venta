'use strict';
const express=require('express');const router=express.Router();const A=require('../services/pgAdaptador');
const permitirRoles=require('../middleware/permitirRoles');
const Solicitud=require('../models/Solicitud');const Sale=require('../models/Sale');const User=require('../models/User');
const service=require('../services/reservasPgService');
const pagosEnLinea=require('../services/pagosEnLinea');
async function marcarPagos(lista){const ids=lista.map(x=>x._pg_id).filter(Boolean);const pagadas=await pagosEnLinea.reservasPagadas(A.pool,ids);return lista.map(x=>x._pg_id?{...x,pagado_en_linea:pagadas.has(Number(x._pg_id))}:x);}
const personal=permitirRoles('Administrador','Superadministrador','Vendedor','Empleado');
const cliente=permitirRoles('Cliente');
const pgRef=s=>String(s||'').startsWith('MONGO:')?String(s).slice(6):`pg:${s}`;
async function pgId(db,raw){const val=String(raw||'');if(val.startsWith('pg:')||/^\d+$/.test(val))return A.numericId(val);
 if(!/^[a-f\d]{24}$/i.test(val))A.fail(400,'Folio inválido.');
 const r=await db.query('SELECT id FROM reservas_pg WHERE referencia_origen=$1',[`MONGO:${val}`]);
 if(!r.rowCount)A.fail(404,'La solicitud no está migrada a PostgreSQL.');return String(r.rows[0].id);}
async function listPG(filtro=null,uid=null){const r=await A.pool.query(`SELECT r.*,d.producto_id,d.cantidad,d.precio_unitario,d.subtotal,p.nombre FROM reservas_pg r LEFT JOIN reserva_detalles_pg d ON d.reserva_id=r.id LEFT JOIN productos p ON p.id=d.producto_id WHERE ($1::text IS NULL OR r.tipo=$1) AND ($2::text IS NULL OR r.cliente_uid=$2) ORDER BY r.creado_en DESC LIMIT 2000`,[filtro,uid]);
 const map=new Map();for(const x of r.rows){const id=String(x.id);if(!map.has(id))map.set(id,{_id:pgRef(x.referencia_origen.startsWith('MONGO:')?x.referencia_origen:x.id),_pg_id:id,tipo:x.tipo,estatus:x.estatus,client_uid:x.cliente_uid||'',client_name:x.cliente_nombre,client_email:'',total:A.num(x.total),nota:x.nota,createdAt:x.creado_en,venta_id:x.venta_id?`pg:${x.venta_id}`:null,items:[],fuente:'PostgreSQL'});
 if(x.producto_id)map.get(id).items.push({product_id:`pg:${x.producto_id}`,name:x.nombre,quantity:A.num(x.cantidad),price:A.num(x.precio_unitario),subtotal:A.num(x.subtotal)});}return [...map.values()];}
async function oldRequests(filter={}){const mongo=await Solicitud.find(filter).sort({createdAt:-1}).limit(500).lean();const pg=await listPG();const copied=new Set(pg.filter(x=>!String(x._id).startsWith('pg:')).map(x=>String(x._id)));
 return mongo.filter(x=>!copied.has(String(x._id)));}
async function create(req,res,body,uid){return A.transaccion(res,async(db)=>{
 const items=await A.convertItems(db,body.items);const reqId=String(body.request_id||`SOL-${require('crypto').randomUUID()}`);
 const out=await service.crear(db,{referencia_origen:reqId,tipo:body.tipo,cliente_uid:body.cliente_uid||'',cliente_nombre:body.cliente_nombre||body.nombre||'Público General',nota:body.nota||'',items},uid);
 return { _id:`pg:${out.reserva.id}`,tipo:body.tipo,estatus:'Pendiente',total:A.num(out.reserva.total),client_name:out.reserva.cliente_nombre,items:out.detalles.map(d=>({product_id:`pg:${d.id}`,quantity:d.cantidad,price:d.precio,subtotal:d.subtotal}))};
 },201);}
router.post('/',...cliente,(req,res)=>create(req,res,{...req.body,cliente_uid:req.user.uid,cliente_nombre:req.perfil.name},req.user.uid));
router.post('/personal',...personal,async(req,res)=>{try{
 let clienteData={};if(req.body.email){const u=await User.findOne({email:String(req.body.email).toLowerCase().trim()}).populate('role_id');if(!u||u.role_id?.name!=='Cliente')return res.status(404).json({error:'Cliente no encontrado.'});clienteData={cliente_uid:u.firebase_uid,cliente_nombre:u.name};}
 else if(String(req.body.nombre||'').trim().length>=2)clienteData={cliente_nombre:req.body.nombre};
 else return res.status(400).json({error:'Escribe el nombre del cliente o selecciona una cuenta.'});
 return create(req,res,{...req.body,...clienteData},req.user.uid);
}catch(e){A.error(res,e);}});
router.get('/mias',...cliente,async(req,res)=>{try{
 const [old,nuevo]=await Promise.all([oldRequests({client_uid:req.user.uid}),listPG(null,req.user.uid)]);
 const refs=new Set(nuevo.map(x=>String(x._id)));res.json(await marcarPagos([...old.filter(x=>!refs.has(String(x._id))),...nuevo].sort((a,b)=>new Date(b.createdAt)-new Date(a.createdAt))));
}catch(e){A.error(res,e);}});
router.get('/mis-compras',...cliente,async(req,res)=>{try{
 const old=await Sale.find({client_uid:req.user.uid}).lean();const r=await A.pool.query(`SELECT v.*,r.tipo FROM ventas_pg v JOIN reservas_pg r ON r.venta_id=v.id WHERE r.cliente_uid=$1 ORDER BY v.creado_en DESC`,[req.user.uid]);
 const pg=r.rows.map(v=>({_id:`pg:${v.id}`,cliente:v.cliente,estatus:v.estatus,tipoPago:v.tipo_pago,origen:v.origen,total:A.num(v.total),createdAt:v.creado_en}));res.json([...old,...pg]);
}catch(e){A.error(res,e);}});
router.get('/clientes',...personal,async(req,res)=>{try{const rows=await User.find().populate('role_id').select('name email firebase_uid role_id').lean();res.json(rows.filter(u=>u.role_id?.name==='Cliente').map(u=>({name:u.name,email:u.email,uid:u.firebase_uid})));}catch(e){A.error(res,e);}});
router.get('/',...personal,async(req,res)=>{try{
 const tipo=['Fiado','Apartado'].includes(req.query.tipo)?req.query.tipo:null,q=String(req.query.q||'').toLowerCase();
 const [pg,old,legacy]=await Promise.all([listPG(tipo),oldRequests(tipo?{tipo}:{}),Sale.find({estatus:{$in:tipo?[tipo]:['Apartado','Fiado']},order_id:null}).lean()]);
 const copied=new Set(pg.filter(x=>!String(x._id).startsWith('pg:')).map(x=>String(x._id)));
 const hist=legacy.map(v=>({_id:String(v._id),_legacy:true,venta_id:v._id,tipo:v.estatus,estatus:'Entregado',client_name:v.cliente||'Público General',total:v.total,createdAt:v.createdAt,items:v.items||[]}));
 const combined=[...pg,...old.filter(x=>!copied.has(String(x._id))),...hist].filter(s=>!q||String(s.client_name||'').toLowerCase().includes(q));
 res.json(await marcarPagos(combined.sort((a,b)=>new Date(b.createdAt)-new Date(a.createdAt))));
}catch(e){A.error(res,e);}});
function accion(action){return [...personal,async(req,res,next)=>{
  if(action==='liquidar' && /^[0-9a-f]{24}$/i.test(req.params.id)){
    const map=await A.pool.query('SELECT id FROM reservas_pg WHERE referencia_origen=$1',[`MONGO:${req.params.id}`]);
    if(!map.rowCount){
      const old=await Sale.findOneAndUpdate({_id:req.params.id,order_id:null,estatus:{$in:['Fiado','Apartado']}},
       {$set:{estatus:'Pagado',tipoPago:req.body?.tipoPago||'Efectivo',fechaPago:new Date()}},{new:true});
      if(old)return res.json({mensaje:'Venta histórica liquidada',venta:old});
    }
  }
  return A.transaccion(res,async(db)=>{
 const id=await pgId(db,req.params.id);let out;
 if(action==='preparar')out=await service.preparar(db,id,req.user.uid);
 if(action==='entregar')out=await service.entregar(db,id,req.body||{},req.user.uid);
 if(action==='cancelar')out=await service.cancelar(db,id,req.user.uid);
 if(action==='liquidar')out=await service.liquidar(db,id,req.body||{});
 return {mensaje:'Solicitud actualizada',solicitud:out.reserva||out,venta:out.venta?{...out.venta,_id:`pg:${out.venta.id}`,total:A.num(out.venta.total)}:null,cambio:out.cambio||0};
 });}];}
router.patch('/:id/autorizar',...accion('preparar'));
router.patch('/:id/entregar',...accion('entregar'));
router.patch('/:id/cancelar',...accion('cancelar'));
router.patch('/:id/rechazar',...accion('cancelar'));
router.patch('/:id/liquidar',...accion('liquidar'));
// La busqueda de Groq y el historial de chat deben seguir en las rutas Mongo existentes.
module.exports=router;
