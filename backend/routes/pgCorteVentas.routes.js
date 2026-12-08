'use strict';
const express=require('express');const router=express.Router();const A=require('../services/pgAdaptador');
const permitirRoles=require('../middleware/permitirRoles');
const Sale=require('../models/Sale');
const { reflejarVentaPorRequestId, iniciarProyeccionVentasMongo } = require('../services/proyeccionVentasMongo');
const personal=permitirRoles('Administrador','Superadministrador','Vendedor','Empleado');
const lectura=permitirRoles('Administrador','Superadministrador','Vendedor','Empleado','Consultor');
const dinero=x=>Number(x).toFixed(2);
async function pgVentas(){const r=await A.pool.query(`SELECT v.*,COALESCE(json_agg(json_build_object('product_id','pg:'||d.producto_id::text,'name',p.nombre,'price',d.precio_unitario,'quantity',d.cantidad,'total',d.subtotal))FILTER(WHERE d.id IS NOT NULL),'[]'::json)items
 FROM ventas_pg v LEFT JOIN venta_detalles_pg d ON d.venta_id=v.id LEFT JOIN productos p ON p.id=d.producto_id GROUP BY v.id ORDER BY v.creado_en DESC LIMIT 2500`);
 return r.rows.map(v=>({_id:`pg:${v.id}`,request_id:v.request_id,user_id:v.usuario_firebase,cliente:v.cliente,origen:v.origen,tipoPago:v.tipo_pago,estatus:v.estatus,total:A.num(v.total),createdAt:v.creado_en,fechaPago:v.pagado_en,
 items:v.items.map(d=>({product_id:d.product_id,name:d.name,price:A.num(d.price),quantity:A.num(d.quantity),total:A.num(d.total)}))}));}
router.get('/',...lectura,async(req,res)=>{try{
 const [legacy,modern]=await Promise.all([Sale.find().lean(),pgVentas()]);const keys=new Set(modern.map(x=>x.request_id));
 res.json([...legacy.filter(v=>!v.request_id||!keys.has(v.request_id)),...modern].sort((a,b)=>new Date(b.createdAt)-new Date(a.createdAt)));
}catch(e){A.error(res,e);}});
const { verificarGeocerca } = require('../middleware/verificarGeocerca');
router.post('/',...personal,verificarGeocerca,async(req,res)=>{
 await A.transaccion(res,async(db)=>{
 if(req.body?.estatus&&req.body.estatus!=='Pagado')A.fail(400,'Los fiados y apartados se registran en Solicitudes.');
 const requestId=String(req.body?.request_id||'').trim().slice(0,120);
 if(!requestId)A.fail(400,'Falta request_id.');const pago=String(req.body.tipoPago||'Efectivo');
 if(!['Efectivo','Tarjeta','Transferencia'].includes(pago))A.fail(400,'Forma de pago inválida.');
 await db.query('SELECT pg_advisory_xact_lock(hashtextextended($1,2026))',[requestId]);
 // Reintentos de una venta anterior al corte no deben vender por segunda vez.
 const mongoPrevia=await Sale.findOne({request_id:requestId}).lean();
 if(mongoPrevia)return mongoPrevia;
 const prev=await db.query('SELECT * FROM ventas_pg WHERE request_id=$1',[requestId]);
 if(prev.rowCount)return {_id:`pg:${prev.rows[0].id}`,total:A.num(prev.rows[0].total),estatus:prev.rows[0].estatus,request_id:requestId};
 const raw=await A.convertItems(db,req.body.items);const qty=new Map();for(const x of raw)qty.set(x.producto_id,(qty.get(x.producto_id)||0)+x.cantidad);
 const ids=[...qty.keys()].sort((a,b)=>Number(a)-Number(b));
 const stock=await db.query('SELECT id,nombre,precio_venta,precio_compra,unidad_codigo,existencias,reservado FROM productos WHERE id=ANY($1::bigint[]) AND activo=TRUE ORDER BY id FOR UPDATE',[ids]);
 if(stock.rowCount!==ids.length)A.fail(404,'Producto no encontrado.');let total=0;const lines=[];
 for(const p of stock.rows){const q=qty.get(String(p.id));if(p.unidad_codigo==='pza'&&!Number.isInteger(q))A.fail(400,`${p.nombre}: cantidad entera requerida.`);
 if(A.num(p.existencias)-A.num(p.reservado)+1e-8<q)A.fail(409,`Existencias insuficientes: ${p.nombre}`);
 const sub=Math.round(A.num(p.precio_venta)*q*100)/100;total+=sub;lines.push({p,q,sub});}
 total=Math.round(total*100)/100;
  // --- Stripe: si la venta trae stripe_session_id, el pago debe estar confirmado ---
 const stripeSid=String(req.body?.stripe_session_id||'').trim();
 if(stripeSid){
  if(pago!=='Tarjeta')A.fail(400,'El pago de Stripe solo aplica a Tarjeta.');
  const sp=await db.query('SELECT * FROM pagos_stripe WHERE session_id=$1 FOR UPDATE',[stripeSid]);
  if(!sp.rowCount)A.fail(404,'Pago de Stripe no encontrado.');
  const f=sp.rows[0];
  if(f.usuario_firebase!==req.user.uid)A.fail(403,'El pago pertenece a otro usuario.');
  if(f.estado!=='pagado')A.fail(402,'El pago de Stripe aún no está confirmado.');
  if(f.request_id!==requestId)A.fail(409,'El pago pertenece a otra venta.');
  if(f.monto_centavos!==Math.round(total*100))A.fail(409,'El monto pagado no coincide con el total de la venta.');
  if(f.venta_request_id&&f.venta_request_id!==requestId)A.fail(409,'Este pago ya se usó en otra venta.');
 }
 const sale=await db.query(`INSERT INTO ventas_pg(request_id,usuario_firebase,cliente,origen,tipo_pago,estatus,total,pagado_en)VALUES($1,$2,$3,'Venta directa',$4,'Pagado',$5,NOW()) RETURNING *`,
 [requestId,req.user.uid,String(req.body?.cliente||'Público General').slice(0,150),pago,dinero(total)]);
  if(stripeSid)await db.query('UPDATE pagos_stripe SET venta_request_id=$2,actualizado_en=NOW() WHERE session_id=$1',[stripeSid,requestId]);
 const detalle=[];
 for(const {p,q,sub} of lines){const ok=await db.query('UPDATE productos SET existencias=existencias-$1 WHERE id=$2 AND existencias-reservado>=$1 RETURNING id',[q,p.id]);if(!ok.rowCount)A.fail(409,'El inventario cambió durante la venta.');
 await db.query('INSERT INTO venta_detalles_pg(venta_id,producto_id,cantidad,precio_unitario,subtotal)VALUES($1,$2,$3,$4,$5)',[sale.rows[0].id,p.id,q,p.precio_venta,dinero(sub)]);
 await db.query(`INSERT INTO movimientos_inventario_pg(producto_id,tipo,delta_stock,referencia,usuario_firebase)VALUES($1,'VENTA',$2,$3,$4)`,[p.id,-q,requestId,req.user.uid]);
 detalle.push({product_id:`pg:${p.id}`,name:p.nombre,price:A.num(p.precio_venta),quantity:q,total:sub});}
 return {_id:`pg:${sale.rows[0].id}`,request_id:requestId,user_id:req.user.uid,estatus:'Pagado',tipoPago:pago,cliente:sale.rows[0].cliente,total,items:detalle,createdAt:sale.rows[0].creado_en};
},201);
 // PostgreSQL ya hizo COMMIT. Mongo es una proyección; si falla, no se revierte
 // la venta ni se vuelve a descontar stock. La conciliación la recuperará.
 if (res.statusCode === 201 && req.body?.request_id) {
   const id = String(req.body.request_id).trim().slice(0,120);
   void reflejarVentaPorRequestId(id)
     .then(r => { if (r.creada) console.log('[B2] Venta reflejada en MongoDB.'); })
     .catch(e => console.error('[B2] Proyección pendiente de reintento:', e.message));
 }
});
router.patch('/:id/pagar',...personal,(req,res)=>A.transaccion(res,async(db)=>{
 const s=String(req.params.id);
 if(!s.startsWith('pg:')){
   // Una venta histórica se cobra en Mongo, sin volver a tocar existencias.
   if(!/^[0-9a-f]{24}$/i.test(s))A.fail(400,'Folio inválido.');
   const updated=await Sale.findOneAndUpdate({_id:s,order_id:null,estatus:{$in:['Fiado','Apartado']}},
    {$set:{estatus:'Pagado',tipoPago:req.body?.tipoPago||'Efectivo',fechaPago:new Date()}},{new:true});
   if(!updated)A.fail(409,'Venta histórica inexistente o ya liquidada.');
   return {mensaje:'Venta histórica liquidada sin afectar inventario',venta:updated};
 }
 const id=A.numericId(s),metodo=req.body?.tipoPago||'Efectivo';if(!['Efectivo','Tarjeta','Transferencia'].includes(metodo))A.fail(400,'Método inválido.');
 const sale=await db.query(`UPDATE ventas_pg SET estatus='Pagado',tipo_pago=$2,pagado_en=NOW() WHERE id=$1 AND estatus='Fiado' RETURNING *`,[id,metodo]);
 if(!sale.rowCount)A.fail(409,'Venta inexistente o ya liquidada.');
 await db.query("UPDATE reservas_pg SET estatus='Pagado',metodo_pago=$2,pagado_en=NOW(),actualizado_en=NOW() WHERE venta_id=$1",[id,metodo]);
 return {mensaje:'Venta pagada sin segundo descuento',venta:{_id:`pg:${id}`,estatus:'Pagado'}};
}));
// Se inicia solo cuando Node trabaja en el modo PostgreSQL del proyecto.
if (process.env.PG_CORTE_HABILITADO === 'true') iniciarProyeccionVentasMongo();
module.exports=router;
