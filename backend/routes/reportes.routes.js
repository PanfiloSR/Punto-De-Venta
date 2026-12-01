const express = require('express');
const router = express.Router();
const permitirRoles = require('../middleware/permitirRoles');
const Sale = require('../models/Sale');
const Product = require('../models/Product');
router.use(permitirRoles('Administrador','Superadministrador','Vendedor','Empleado','Consultor'));

function fechas(req){
  const periodo = ['dia','semana','mes'].includes(req.query.periodo) ? req.query.periodo : 'dia';
  const texto = String(req.query.fecha || '').slice(0,10);
  const fecha = /^\d{4}-\d{2}-\d{2}$/.test(texto) ? new Date(`${texto}T12:00:00Z`) : new Date();
  if(!Number.isFinite(fecha.getTime())) throw Object.assign(new Error('Fecha inválida'),{http:400});
  let inicio;
  if(periodo==='mes')inicio=new Date(Date.UTC(fecha.getUTCFullYear(),fecha.getUTCMonth(),1,6));
  else if(periodo==='semana'){
    const ajuste=(fecha.getUTCDay()+6)%7;
    inicio=new Date(Date.UTC(fecha.getUTCFullYear(),fecha.getUTCMonth(),fecha.getUTCDate()-ajuste,6));
  } else inicio=new Date(Date.UTC(fecha.getUTCFullYear(),fecha.getUTCMonth(),fecha.getUTCDate(),6));
  let fin=new Date(inicio);
  if(periodo==='mes')fin=new Date(Date.UTC(fecha.getUTCFullYear(),fecha.getUTCMonth()+1,1,6));
  else fin.setUTCDate(fin.getUTCDate()+(periodo==='semana'?7:1));
  return {periodo,inicio,fin};
}
const redondear=x=>Math.round(x*100)/100;
async function generar(req){
  const {periodo,inicio,fin}=fechas(req);
  const ventas=await Sale.find({createdAt:{$gte:inicio,$lt:fin}}).sort({createdAt:1}).lean();
  const ids=[...new Set(ventas.flatMap(v=>(v.items||[]).map(i=>String(i.product_id))))];
  const precios=await Product.find({_id:{$in:ids.filter(id=>/^[0-9a-f]{24}$/i.test(id))}}).select('purchase_price').lean();
  const costoActual=new Map(precios.map(p=>[String(p._id),Number(p.purchase_price?.toString()||0)]));
  const registros=ventas.map(v=>{
    const costoEstimado=(v.items||[]).reduce((s,i)=>s+Number(i.quantity||0)*(Number(i.purchase_unit_price??costoActual.get(String(i.product_id))??0)),0);
    return {id:String(v._id),fecha:v.createdAt,cliente:v.cliente||'Público General',
      origen:v.origen||'Venta directa',estado:v.estatus||'Pagado',metodo:v.tipoPago||'',
      total:redondear(Number(v.total||0)),costo_estimado:redondear(costoEstimado),
      utilidad_estimada:redondear(Number(v.total||0)-costoEstimado),
      productos:(v.items||[]).map(i=>`${i.name} x ${i.quantity}`).join(' | ')};
  });
  const pagadas=registros.filter(x=>x.estado==='Pagado');
  const pendientes=registros.filter(x=>x.estado!=='Pagado');
  return {periodo,desde:inicio.toISOString(),hasta:fin.toISOString(),
    nota:'Utilidad BRUTA ESTIMADA, calculada con los costos actuales si no existen costos históricos. No incluye gastos, impuestos, descuentos ni devoluciones.',
    resumen:{ventas:registros.length,total_facturado:redondear(registros.reduce((s,x)=>s+x.total,0)),
      ingresos_cobrados:redondear(pagadas.reduce((s,x)=>s+x.total,0)),
      cobros_pendientes:redondear(pendientes.reduce((s,x)=>s+x.total,0)),
      utilidad_bruta_estimada_cobrada:redondear(pagadas.reduce((s,x)=>s+x.utilidad_estimada,0))},registros};
}
router.get('/',async(req,res)=>{try{res.json(await generar(req));}catch(e){res.status(e.http||500).json({error:e.message});}});
router.get('/excel',async(req,res)=>{
  try{
    const datos=await generar(req);
    const ExcelJS=require('exceljs');
    const wb=new ExcelJS.Workbook();wb.creator='Punto de Venta';
    const hoja=wb.addWorksheet('Ventas');
    hoja.mergeCells('A1:I1');hoja.getCell('A1').value='PUNTO DE VENTA | REPORTE DE VENTAS';
    hoja.getCell('A1').font={bold:true,size:15,color:{argb:'FF002254'}};
    hoja.mergeCells('A2:I2');hoja.getCell('A2').value=`Periodo: ${datos.periodo} | ${datos.desde.slice(0,10)} a ${datos.hasta.slice(0,10)} (fin exclusivo, hora CDMX)`;
    hoja.addRow([]);
    hoja.addRow(['Ventas',datos.resumen.ventas,'Facturado',datos.resumen.total_facturado,'Cobrado',datos.resumen.ingresos_cobrados,'Pendiente',datos.resumen.cobros_pendientes]);
    hoja.addRow(['Utilidad bruta estimada (pagada)',datos.resumen.utilidad_bruta_estimada_cobrada]);
    hoja.addRow([]);
    const headers=['Folio','Fecha (UTC)','Cliente','Origen','Estado','Método','Total','Utilidad estimada','Productos'];
    const header=hoja.addRow(headers);header.eachCell(c=>{c.fill={type:'pattern',pattern:'solid',fgColor:{argb:'FF002254'}};c.font={bold:true,color:{argb:'FFFFFFFF'}};});
    for(const v of datos.registros){const row=hoja.addRow([v.id,new Date(v.fecha),v.cliente,v.origen,v.estado,v.metodo,v.total,v.utilidad_estimada,v.productos]);row.getCell(2).numFmt='dd/mm/yyyy hh:mm';row.getCell(7).numFmt='"$"#,##0.00';row.getCell(8).numFmt='"$"#,##0.00';}
    [25,21,27,17,13,17,15,21,48].forEach((w,i)=>hoja.getColumn(i+1).width=w);
    hoja.autoFilter={from:{row:7,column:1},to:{row:7+datos.registros.length,column:9}};
    hoja.addRow([]);hoja.mergeCells(`A${hoja.rowCount+1}:I${hoja.rowCount+1}`);hoja.getCell(`A${hoja.rowCount}`).value=datos.nota;
    const buffer=await wb.xlsx.writeBuffer();
    res.setHeader('Content-Type','application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');
    res.setHeader('Content-Disposition',`attachment; filename="ventas_${datos.periodo}_${datos.desde.slice(0,10)}.xlsx"`);
    return res.send(Buffer.from(buffer));
  }catch(e){console.error('[Reportes]',e);res.status(e.http||500).json({error:'No se pudo generar Excel. Confirma npm install exceljs.'});}
});
module.exports=router;
