'use strict';
const round = n => Math.round((n + Number.EPSILON) * 100) / 100;
const numero = v => Number(v ?? 0);
const costo = v => v == null || !Number.isFinite(Number(v)) ? null : Number(v);
function fechas(query = {}) {
  const periodo = ['dia','semana','mes'].includes(query.periodo) ? query.periodo : 'dia';
  const raw = String(query.fecha || new Date(Date.now()-21600000).toISOString().slice(0,10));
  const fecha = new Date(`${raw}T12:00:00Z`);
  if (!/^\d{4}-\d{2}-\d{2}$/.test(raw) || !Number.isFinite(fecha.getTime()) || fecha.toISOString().slice(0,10)!==raw) throw Object.assign(new Error('Fecha inválida.'),{http:400});
  const y=fecha.getUTCFullYear(),m=fecha.getUTCMonth(),d=fecha.getUTCDate();
  const inicio=new Date(Date.UTC(y,m,periodo==='mes'?1:periodo==='semana'?d-(fecha.getUTCDay()+6)%7:d,6));
  const fin=new Date(inicio);
  if(periodo==='mes')fin.setUTCMonth(fin.getUTCMonth()+1);else fin.setUTCDate(fin.getUTCDate()+(periodo==='semana'?7:1));
  return {periodo,inicio,fin};
}
function preparar({mongo=[],pg=[],costos=new Map(),usuarios=new Map(),periodo,inicio,fin}) {
  const keys=new Set(pg.map(v=>v.request_id).filter(Boolean));
  const regs=[...mongo.filter(v=>!v.request_id||!keys.has(v.request_id)).map(v=>({id:String(v._id),usuario_id:v.user_id,fecha:v.createdAt,cliente:v.cliente,origen:v.origen,estado:v.estatus,metodo:v.tipoPago,total:numero(v.total),items:(v.items||[]).map(i=>({id:String(i.product_id),nombre:i.name,cantidad:numero(i.quantity),importe:numero(i.total??numero(i.price)*numero(i.quantity)),costo:costo(i.purchase_unit_price??costos.get(String(i.product_id)))}))})),...pg.map(v=>({id:`pg:${v.id}`,usuario_id:v.usuario_firebase,fecha:v.creado_en,cliente:v.cliente,origen:v.origen,estado:v.estatus,metodo:v.tipo_pago,total:numero(v.total),items:(v.items||[]).map(i=>({id:String(i.id),nombre:i.nombre,cantidad:numero(i.cantidad),importe:numero(i.importe),costo:costo(i.costo)}))}))];
  const porUsuario=new Map(), porProducto=new Map();
  for(const r of regs){
    r.usuario_id=String(r.usuario_id||'Sin registro');r.usuario=usuarios.get(r.usuario_id)||r.usuario_id;
    r.cliente=r.cliente||'Público General';r.origen=r.origen||'Venta directa';r.total=round(r.total);
    r.productos=r.items.map(i=>`${i.nombre||i.id} x ${i.cantidad}`).join(' | ');
    r.costo_estimado=r.items.length&&r.items.every(i=>i.costo!==null)?round(r.items.reduce((s,i)=>s+i.cantidad*i.costo,0)):null;
    r.utilidad_estimada=r.costo_estimado===null?null:round(r.total-r.costo_estimado);
    const u=porUsuario.get(r.usuario_id)||{id:r.usuario_id,usuario:r.usuario,ventas:0,facturado:0,cobrado:0,pendiente:0};
    u.ventas++;u.facturado+=r.total;if(r.estado==='Pagado')u.cobrado+=r.total;else u.pendiente+=r.total;porUsuario.set(r.usuario_id,u);
    // Ranking de ventas pagadas; no sumar reservas pendientes como productos vendidos.
    if(r.estado==='Pagado')for(const i of r.items){const p=porProducto.get(i.id)||{id:i.id,nombre:i.nombre||i.id,cantidad:0,importe:0};p.cantidad+=i.cantidad;p.importe+=i.importe;porProducto.set(i.id,p);}
  }
  regs.sort((a,b)=>new Date(a.fecha)-new Date(b.fecha));const pagadas=regs.filter(r=>r.estado==='Pagado');const conocidas=pagadas.filter(r=>r.utilidad_estimada!==null);
  const sum=(rows,field)=>round(rows.reduce((s,r)=>s+r[field],0));
  return {periodo,desde:inicio.toISOString(),hasta:fin.toISOString(),nota:'Periodo por fecha de creación (hora centro de México, UTC−06). Cobrado = ventas del periodo con estatus Pagado; no es flujo de caja por fecha de pago. Utilidad bruta estimada con costos actuales o históricos disponibles; excluye ventas sin costo completo, impuestos y devoluciones.',resumen:{ventas:regs.length,total_facturado:sum(regs,'total'),ingresos_cobrados:sum(pagadas,'total'),cobros_pendientes:sum(regs.filter(r=>r.estado!=='Pagado'),'total'),utilidad_bruta_estimada_cobrada:conocidas.length||!pagadas.length?sum(conocidas,'utilidad_estimada'):null,ventas_pagadas_sin_costo:pagadas.length-conocidas.length},registros:regs,ventas_por_usuario:[...porUsuario.values()].map(u=>({...u,facturado:round(u.facturado),cobrado:round(u.cobrado),pendiente:round(u.pendiente)})).sort((a,b)=>b.facturado-a.facturado),mas_vendidos:[...porProducto.values()].map(p=>({...p,cantidad:Math.round(p.cantidad*1000000)/1000000,importe:round(p.importe)})).sort((a,b)=>b.cantidad-a.cantidad||a.id.localeCompare(b.id))};
}
module.exports={fechas,preparar};
