'use strict';
const express = require('express');
const fs = require('fs');
const path = require('path');
const router = express.Router();
const permiso = require('../middleware/permitirRoles');
const A = require('../services/pgAdaptador');
const Sale = require('../models/Sale');

router.use(...permiso('Administrador', 'Superadministrador', 'Consultor'));

const round = (v) => Math.round((Number(v) || 0) * 100) / 100;
const currencyFmt = '"$"#,##0.00';

function fechas(req) {
  const periodo = ['dia', 'semana', 'mes'].includes(req.query.periodo) ? req.query.periodo : 'dia';
  const raw = String(req.query.fecha || new Date().toISOString().slice(0, 10)).slice(0, 10);
  if (!/^\d{4}-\d{2}-\d{2}$/.test(raw)) A.fail(400, 'Fecha inválida.');
  const fecha = new Date(`${raw}T12:00:00Z`);
  if (!Number.isFinite(fecha.getTime())) A.fail(400, 'Fecha inválida.');

  let inicio;
  if (periodo === 'mes') {
    inicio = new Date(Date.UTC(fecha.getUTCFullYear(), fecha.getUTCMonth(), 1, 6));
  } else if (periodo === 'semana') {
    inicio = new Date(Date.UTC(fecha.getUTCFullYear(), fecha.getUTCMonth(), fecha.getUTCDate() - ((fecha.getUTCDay() + 6) % 7), 6));
  } else {
    inicio = new Date(Date.UTC(fecha.getUTCFullYear(), fecha.getUTCMonth(), fecha.getUTCDate(), 6));
  }
  const fin = new Date(inicio);
  if (periodo === 'mes') fin.setUTCMonth(fin.getUTCMonth() + 1);
  else fin.setUTCDate(fin.getUTCDate() + (periodo === 'semana' ? 7 : 1));
  return { periodo, inicio, fin, raw };
}

function esPagada(estado) {
  return String(estado || '').toLowerCase() === 'pagado';
}

function toCentroLabel(date, periodo, index = 0) {
  const d = new Date(date);
  if (periodo === 'dia') {
    return `${String(d.getUTCHours()).padStart(2, '0')}:00`;
  }
  if (periodo === 'semana') {
    const dias = ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'];
    const dayIndex = (d.getUTCDay() + 6) % 7;
    return `${dias[dayIndex]} ${String(d.getUTCDate()).padStart(2, '0')}`;
  }
  return `Semana ${index + 1}`;
}

function construirBuckets(periodo, inicio, fin) {
  const buckets = [];
  let cursor = new Date(inicio);
  if (periodo === 'dia') {
    const inicioHora = new Date(inicio);
    inicioHora.setUTCHours(7, 0, 0, 0);
    const finHora = new Date(inicio);
    finHora.setUTCHours(22, 0, 0, 0);
    cursor = inicioHora;
    let i = 0;
    while (cursor <= finHora) {
      const a = new Date(cursor);
      const b = new Date(cursor);
      b.setUTCHours(b.getUTCHours() + 1);
      buckets.push({ index: i, inicio: a, fin: b, etiqueta: toCentroLabel(a, 'dia', i) });
      cursor = b;
      i += 1;
    }
    return buckets;
  }
  if (periodo === 'semana') {
    for (let i = 0; i < 7; i += 1) {
      const a = new Date(cursor);
      const b = new Date(cursor);
      b.setUTCDate(b.getUTCDate() + 1);
      buckets.push({ index: i, inicio: a, fin: b, etiqueta: toCentroLabel(a, 'semana', i) });
      cursor = b;
    }
    return buckets;
  }
  let i = 0;
  while (cursor < fin) {
    const a = new Date(cursor);
    const b = new Date(cursor);
    b.setUTCDate(b.getUTCDate() + 1);
    buckets.push({ index: i, inicio: a, fin: b, etiqueta: String(a.getUTCDate()).padStart(2, '0') });
    cursor = b;
    i += 1;
  }
  return buckets;
}

function agruparTiempo(registros, periodo, inicio, fin) {
  const buckets = construirBuckets(periodo, inicio, fin).map((b) => ({
    ...b,
    total: 0,
    cobradas: 0,
    movimientos: 0,
    utilidad: 0,
  }));

  for (const r of registros) {
    const fecha = new Date(r.fecha);
    const bucket = buckets.find((b) => fecha >= b.inicio && fecha < b.fin);
    if (!bucket) continue;
    bucket.total = round(bucket.total + Number(r.total || 0));
    bucket.movimientos += 1;
    if (esPagada(r.estado)) {
      bucket.cobradas = round(bucket.cobradas + Number(r.total || 0));
      bucket.utilidad = round(bucket.utilidad + Number(r.utilidad_estimada || 0));
    }
  }

  return buckets.map((b) => ({
    etiqueta: b.etiqueta,
    total: round(b.total),
    cobradas: round(b.cobradas),
    movimientos: b.movimientos,
    utilidad: round(b.utilidad),
  }));
}

function agruparClave(registros, selector, { ordenarPorTotal = true } = {}) {
  const map = new Map();
  for (const r of registros) {
    const key = selector(r);
    const current = map.get(key) || { nombre: key, total: 0, cantidad: 0 };
    current.total = round(current.total + Number(r.total || 0));
    current.cantidad += 1;
    map.set(key, current);
  }
  const values = [...map.values()];
  values.sort((a, b) => ordenarPorTotal ? b.total - a.total : b.cantidad - a.cantidad);
  return values;
}

function topProductos(registros, limite = 8) {
  const map = new Map();
  for (const r of registros) {
    const items = Array.isArray(r.items_detalle) ? r.items_detalle : [];
    for (const item of items) {
      const nombre = String(item.nombre || item.name || 'Producto');
      const qty = Number(item.cantidad || item.quantity || 0);
      const subtotal = Number(item.subtotal || item.total || 0);
      const current = map.get(nombre) || { nombre, unidades: 0, total: 0 };
      current.unidades += qty;
      current.total = round(current.total + subtotal);
      map.set(nombre, current);
    }
  }
  return [...map.values()].sort((a, b) => b.unidades - a.unidades || b.total - a.total).slice(0, limite);
}

async function generar(req) {
  const { periodo, inicio, fin } = fechas(req);
  const [mongo, pg] = await Promise.all([
    Sale.find({ createdAt: { $gte: inicio, $lt: fin } }).lean(),
    A.pool.query(
      `SELECT v.id,v.request_id,v.cliente,v.origen,v.tipo_pago,v.estatus,v.total,v.creado_en,
      COALESCE(SUM(d.cantidad*COALESCE(p.precio_compra,0)),0) AS costo_estimado,
      COALESCE(string_agg(p.nombre||' x '||d.cantidad::text,' | '),'') AS productos,
      json_agg(json_build_object('nombre', p.nombre, 'cantidad', d.cantidad, 'subtotal', (d.cantidad * d.precio_unitario))
      ORDER BY p.nombre) FILTER (WHERE d.id IS NOT NULL) AS items_detalle
      FROM ventas_pg v
      LEFT JOIN venta_detalles_pg d ON d.venta_id=v.id
      LEFT JOIN productos p ON p.id=d.producto_id
      WHERE v.creado_en >= $1 AND v.creado_en < $2
      GROUP BY v.id`,
      [inicio, fin],
    ),
  ]);

  const pgKeys = new Set(pg.rows.map((r) => r.request_id).filter(Boolean));
  const mongoRegs = mongo
    .filter((x) => !x.request_id || !pgKeys.has(x.request_id))
    .map((v) => ({
      id: String(v._id),
      fecha: v.createdAt,
      cliente: v.cliente || 'Público General',
      origen: v.origen || 'Venta directa',
      estado: v.estatus || 'Pagado',
      metodo: v.tipoPago || 'No especificado',
      total: round(Number(v.total) || 0),
      costo_estimado: round((v.items || []).reduce((s, i) => s + Number(i.quantity || 0) * Number(i.purchase_unit_price || 0), 0)),
      productos: (v.items || []).map((i) => `${i.name} x ${i.quantity}`).join(' | '),
      items_detalle: (v.items || []).map((i) => ({ nombre: i.name, cantidad: Number(i.quantity || 0), subtotal: round(Number(i.quantity || 0) * Number(i.sale_unit_price || i.price || 0)) })),
      vendedor: v.usuarioNombre || v.vendedor || 'Sin asignar',
    }));

  const pgRegs = pg.rows.map((v) => ({
    id: `pg:${v.id}`,
    fecha: v.creado_en,
    cliente: v.cliente || 'Público General',
    origen: v.origen || 'Venta directa',
    estado: v.estatus || 'Pagado',
    metodo: v.tipo_pago || 'No especificado',
    total: round(Number(v.total)),
    costo_estimado: round(Number(v.costo_estimado)),
    productos: v.productos || '',
    items_detalle: Array.isArray(v.items_detalle) ? v.items_detalle : [],
    vendedor: 'Caja PostgreSQL',
  }));

  const regs = [...mongoRegs, ...pgRegs].map((r) => ({
    ...r,
    utilidad_estimada: round(Number(r.total || 0) - Number(r.costo_estimado || 0)),
  }));

  regs.sort((a, b) => new Date(a.fecha) - new Date(b.fecha));
  const pagadas = regs.filter((x) => esPagada(x.estado));
  const pendientes = regs.filter((x) => !esPagada(x.estado));
  const sinCosto = pagadas.filter((x) => Number(x.costo_estimado || 0) === 0);

  return {
    periodo,
    desde: inicio.toISOString(),
    hasta: fin.toISOString(),
    nota: 'Periodo por fecha de creación (hora centro de México, UTC−06). Cobrado = ventas del periodo con estatus Pagado; no es flujo de caja por fecha de pago. Utilidad bruta estimada con costos actuales o históricos disponibles; excluye ventas sin costo completo, impuestos y devoluciones.',
    resumen: {
      ventas: regs.length,
      total_facturado: round(regs.reduce((s, x) => s + x.total, 0)),
      ingresos_cobrados: round(pagadas.reduce((s, x) => s + x.total, 0)),
      cobros_pendientes: round(pendientes.reduce((s, x) => s + x.total, 0)),
      utilidad_bruta_estimada_cobrada: round(pagadas.reduce((s, x) => s + (x.costo_estimado > 0 ? x.utilidad_estimada : 0), 0)),
      ventas_pagadas_sin_costo: sinCosto.length,
    },
    series_tiempo: agruparTiempo(regs, periodo, inicio, fin),
    metodos_pago: agruparClave(regs, (r) => r.metodo || 'No especificado'),
    tipos_venta: agruparClave(regs, (r) => r.origen || 'Venta directa'),
    estatus_venta: agruparClave(regs, (r) => r.estado || 'Sin estado', { ordenarPorTotal: false }),
    ventas_por_vendedor: agruparClave(regs, (r) => r.vendedor || 'Sin asignar'),
    top_productos: topProductos(regs),
    registros: regs,
  };
}

router.get('/', async (req, res) => {
  try {
    res.json(await generar(req));
  } catch (e) {
    A.error(res, e);
  }
});

router.get('/excel', async (req,res)=>{
  try {
    const d=await generar(req);
    const bytes=await require('../services/reporteExcel').crearExcel(d);
    res.setHeader('Content-Type','application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');
    res.setHeader('Content-Disposition',`attachment; filename="ventas_${d.periodo}_${d.desde.slice(0,10)}.xlsx"`);
    res.setHeader('Cache-Control','no-store');
    res.send(bytes);
  } catch(e){ A.error(res,e); }
});
module.exports=router;
