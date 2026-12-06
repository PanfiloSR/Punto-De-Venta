const express = require('express');
const router = express.Router();
const permitirRoles = require('../middleware/permitirRoles');
router.use(permitirRoles('Administrador','Superadministrador','Vendedor','Empleado'));
const Sale = require('../models/Sale');
const mongoose = require('mongoose');
const Solicitud = require('../models/Solicitud');
const verificarJWT = require('../middleware/verificarJWT')

// GET /api/ventas - Obtener lista de ventas
router.get('/', verificarJWT, async (req, res) => {
  try {
    const ventas = await Sale.find().sort({ createdAt: -1 });
    res.json(ventas);
  } catch (error) {
    res.status(500).json({ mensaje: 'Error al obtener las ventas', error: error.message });
  }
});

// Venta directa: el importe se calcula en el servidor y el inventario se
// descuenta atómicamente. Fiados/apartados nuevos van a /api/solicitudes/personal.
const { verificarGeocerca } = require('../middleware/verificarGeocerca');
router.post('/', verificarJWT, verificarGeocerca, async (req, res) => {
  const Product = require('../models/Product');
  const tipo = String(req.body?.estatus || 'Pagado');
  if (tipo !== 'Pagado') return res.status(400).json({error:'Registra fiados y apartados desde Solicitudes.'});
  const pago = String(req.body?.tipoPago || 'Efectivo');
  if (!['Efectivo','Tarjeta','Transferencia'].includes(pago)) return res.status(400).json({error:'Forma de pago inválida.'});
  const requestId = String(req.body?.request_id || '').trim().slice(0,120);
  if(!requestId) return res.status(400).json({error:'Falta request_id para evitar duplicar ventas.'});
  const entradas = req.body?.items;
  if(!Array.isArray(entradas)||!entradas.length||entradas.length>100)return res.status(400).json({error:'Lista de productos inválida.'});
  const cantidades=new Map();
  for(const it of entradas){
    const id=String(it.product_id || it.id || '');const q=Number(it.quantity ?? it.cantidad);
    if(!mongoose.isValidObjectId(id)||!Number.isFinite(q)||q<=0||q>10000)return res.status(400).json({error:'Producto o cantidad inválida.'});
    cantidades.set(id,(cantidades.get(id)||0)+q);
  }
  const previo=await Sale.findOne({request_id:requestId});
  if(previo)return res.status(200).json(previo);
  const session=await mongoose.startSession();
  try{
    let venta;
    await session.withTransaction(async()=>{
      // Doble comprobación dentro de la transacción: resistente a reintentos.
      const ya=await Sale.findOne({request_id:requestId}).session(session);
      if(ya){venta=ya;return;}
      const encontrados=await Product.find({_id:{$in:[...cantidades.keys()]}}).session(session);
      if(encontrados.length!==cantidades.size)throw Object.assign(new Error('Producto no encontrado.'),{http:404});
      let total=0;const items=[];
      for(const p of encontrados){
        const quantity=cantidades.get(String(p._id));
        if((p.unit==='pza'||!p.is_fractional)&&!Number.isInteger(quantity))throw Object.assign(new Error(`${p.name}: cantidad entera requerida.`),{http:400});
        const precio=Number(p.sale_price?.toString()||0);
        const costo=Number(p.purchase_price?.toString()||0);
        const disponible=await Product.findOneAndUpdate({_id:p._id,$expr:{$gte:[{$subtract:[{$toDouble:'$stock'},{$ifNull:['$reserved_stock',0]}]},quantity]}},
          {$inc:{stock:mongoose.Types.Decimal128.fromString(String(-quantity))}},{session,new:true});
        if(!disponible)throw Object.assign(new Error(`Stock insuficiente de ${p.name} (considerando reservas).`),{http:409});
        const importe=Math.round(precio*quantity*100)/100;total+=importe;
        items.push({product_id:String(p._id),name:p.name,price:precio,quantity,total:importe,purchase_unit_price:costo});
      }
      total=Math.round(total*100)/100;
      [venta]=await Sale.create([{request_id:requestId,user_id:req.user?.uid||'sin_id',
        cliente:String(req.body?.cliente||'Público General').slice(0,100),origen:'Venta directa',
        tipoPago:pago,estatus:'Pagado',fechaPago:new Date(),total,items}],{session});
    });
    return res.status(201).json(venta);
  }catch(e){
    // Si la respuesta del servidor se perdió tras un commit, el reintento
    // recupera la misma venta y nunca descuenta nuevamente.
    if(e.code===11000){const anterior=await Sale.findOne({request_id:requestId});if(anterior)return res.json(anterior);}
    console.error('[Venta directa]',e.message);
    return res.status(e.http||500).json({error:e.http?e.message:'No se pudo completar la venta.'});
  }finally{await session.endSession();}
});

// Liquidar venta, sincronizando el estado de la solicitud que la originó.
router.patch('/:id/pagar', verificarJWT, async (req,res)=>{
  const metodo=['Efectivo','Tarjeta','Transferencia'].includes(req.body?.tipoPago)?req.body.tipoPago:'Efectivo';
  const session=await mongoose.startSession();
  try {
    let venta;
    await session.withTransaction(async()=>{
      venta=await Sale.findOneAndUpdate({_id:req.params.id,estatus:{$in:['Fiado','Apartado']}},
        {$set:{estatus:'Pagado',tipoPago:metodo,fechaPago:new Date()}},{session,new:true});
      if(!venta)throw Object.assign(new Error('Esta venta no está pendiente de pago.'),{http:409});
      if(venta.order_id)await Solicitud.updateOne({_id:venta.order_id,estatus:'Entregado'},{$set:{estatus:'Pagado'}},{session});
    });
    res.json({mensaje:'Venta pagada',venta});
  }catch(e){res.status(e.http||500).json({error:e.http?e.message:'No se pudo registrar pago.'});}
  finally{await session.endSession();}
});
module.exports = router;
