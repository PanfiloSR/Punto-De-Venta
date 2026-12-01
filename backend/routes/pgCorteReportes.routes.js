'use strict';
const express=require('express');const router=express.Router();const permiso=require('../middleware/permitirRoles');
const A=require('../services/pgAdaptador');const Sale=require('../models/Sale');
router.use(...permiso('Administrador','Superadministrador','Vendedor','Empleado','Consultor'));
function fechas(req){
 const periodo=['dia','semana','mes'].includes(req.query.periodo)?req.query.periodo:'dia';
 const raw=String(req.query.fecha||new Date().toISOString().slice(0,10)).slice(0,10);
 if(!/^\d{4}-\d{2}-\d{2}$/.test(raw))A.fail(400,'Fecha inválida.');const fecha=new Date(`${raw}T12:00:00Z`);
 if(!Number.isFinite(fecha.getTime()))A.fail(400,'Fecha inválida.');
 let inicio;if(periodo==='mes')inicio=new Date(Date.UTC(fecha.getUTCFullYear(),fecha.getUTCMonth(),1,6));
 else if(periodo==='semana')inicio=new Date(Date.UTC(fecha.getUTCFullYear(),fecha.getUTCMonth(),fecha.getUTCDate()-(fecha.getUTCDay()+6)%7,6));
 else inicio=new Date(Date.UTC(fecha.getUTCFullYear(),fecha.getUTCMonth(),fecha.getUTCDate(),6));
 const fin=new Date(inicio);if(periodo==='mes')fin.setUTCMonth(fin.getUTCMonth()+1);else fin.setUTCDate(fin.getUTCDate()+(periodo==='semana'?7:1));
 return {periodo,inicio,fin};
}
const round=v=>Math.round(v*100)/100;
async function generar(req){const {periodo,inicio,fin}=fechas(req);
 const [mongo,pg]=await Promise.all([
 Sale.find({createdAt:{$gte:inicio,$lt:fin}}).lean(),
 A.pool.query(`SELECT v.id,v.request_id,v.cliente,v.origen,v.tipo_pago,v.estatus,v.total,v.creado_en,
 COALESCE(SUM(d.cantidad*COALESCE(p.precio_compra,0)),0) AS costo_estimado,
 COALESCE(string_agg(p.nombre||' x '||d.cantidad::text,' | '),'') AS productos
 FROM ventas_pg v LEFT JOIN venta_detalles_pg d ON d.venta_id=v.id LEFT JOIN productos p ON p.id=d.producto_id
 WHERE v.creado_en >= $1 AND v.creado_en < $2 GROUP BY v.id`,[inicio,fin])]);
 const pgKeys=new Set(pg.rows.map(r=>r.request_id));
 const regs=[...mongo.filter(x=>!x.request_id||!pgKeys.has(x.request_id)).map(v=>({id:String(v._id),fecha:v.createdAt,cliente:v.cliente||'Público General',origen:v.origen||'Venta directa',estado:v.estatus,metodo:v.tipoPago||'',total:round(Number(v.total)||0),costo_estimado:round((v.items||[]).reduce((s,i)=>s+Number(i.quantity||0)*Number(i.purchase_unit_price||0),0)),productos:(v.items||[]).map(i=>`${i.name} x ${i.quantity}`).join(' | ')})),
 ...pg.rows.map(v=>({id:`pg:${v.id}`,fecha:v.creado_en,cliente:v.cliente,origen:v.origen,estado:v.estatus,metodo:v.tipo_pago,total:round(Number(v.total)),costo_estimado:round(Number(v.costo_estimado)),productos:v.productos}))];
 for(const r of regs)r.utilidad_estimada=round(r.total-r.costo_estimado);
 regs.sort((a,b)=>new Date(a.fecha)-new Date(b.fecha));const pagadas=regs.filter(x=>x.estado==='Pagado');
 return {periodo,desde:inicio.toISOString(),hasta:fin.toISOString(),
 nota:'Utilidad bruta aproximada (en PostgreSQL se usan costos actuales; en ventas históricas sin costo registrado se usa 0). No incluye impuestos ni devoluciones.',
 resumen:{ventas:regs.length,total_facturado:round(regs.reduce((s,x)=>s+x.total,0)),ingresos_cobrados:round(pagadas.reduce((s,x)=>s+x.total,0)),cobros_pendientes:round(regs.filter(x=>x.estado!=='Pagado').reduce((s,x)=>s+x.total,0)),utilidad_bruta_estimada_cobrada:round(pagadas.reduce((s,x)=>s+x.utilidad_estimada,0))},registros:regs};
}
router.get('/',async(req,res)=>{try{res.json(await generar(req));}catch(e){A.error(res,e);}});
router.get('/excel',async(req,res)=>{try{const d=await generar(req);const ExcelJS=require('exceljs');const book=new ExcelJS.Workbook();const sh=book.addWorksheet('Ventas');
 sh.addRow(['PUNTO DE VENTA - VENTAS MONGO Y POSTGRESQL']);sh.addRow([`Periodo ${d.periodo} (${d.desde.slice(0,10)} a ${d.hasta.slice(0,10)})`]);sh.addRow(['Facturado',d.resumen.total_facturado,'Cobrado',d.resumen.ingresos_cobrados,'Pendiente',d.resumen.cobros_pendientes]);sh.addRow([]);
 const head=sh.addRow(['Folio','Fecha','Cliente','Origen','Estado','Método','Total','Utilidad estimada','Productos']);head.eachCell(c=>{c.font={bold:true,color:{argb:'FFFFFFFF'}};c.fill={type:'pattern',pattern:'solid',fgColor:{argb:'FF002254'}};});
 for(const v of d.registros){const r=sh.addRow([v.id,new Date(v.fecha),v.cliente,v.origen,v.estado,v.metodo,v.total,v.utilidad_estimada,v.productos]);r.getCell(2).numFmt='dd/mm/yyyy hh:mm';for(const idx of [7,8])r.getCell(idx).numFmt='"$"#,##0.00';}
 [25,21,27,17,13,17,15,21,48].forEach((w,i)=>sh.getColumn(i+1).width=w);sh.addRow([]);sh.addRow([d.nota]);
 const bytes=await book.xlsx.writeBuffer();res.setHeader('Content-Type','application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');res.setHeader('Content-Disposition',`attachment;filename="ventas_${d.periodo}.xlsx"`);res.send(Buffer.from(bytes));
 }catch(e){A.error(res,e);}});
module.exports=router;
