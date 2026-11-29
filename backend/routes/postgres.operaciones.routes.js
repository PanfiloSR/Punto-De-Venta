'use strict';
// Operaciones nativas PostgreSQL, independientes de las rutas MongoDB actuales.
// NO se montan en Flutter hasta realizar un corte integral y migrar las solicitudes.
const express = require('express');
const router = express.Router();
const pool = require('../config/postgres');
const permitirRoles = require('../middleware/permitirRoles');
const personal = permitirRoles('Administrador', 'Superadministrador', 'Vendedor', 'Empleado');
const lectura = permitirRoles('Administrador', 'Superadministrador', 'Vendedor', 'Empleado', 'Consultor');

const errorHttp = (status, message) => Object.assign(new Error(message), { status });
const habilitado = (req, res, next) => {
  if (process.env.PG_OPERACIONES_HABILITADAS !== 'true') {
    return res.status(503).json({ error: 'Operaciones PostgreSQL desactivadas. Las ventas actuales continúan en MongoDB.' });
  }
  next();
};

// Inventario: endpoint de solo lectura para inspeccionar stock libre.
router.get('/inventario', ...lectura, async (req, res) => {
  try {
    const r = await pool.query(`
      SELECT id, nombre, codigo_barras, unidad_codigo,
             precio_venta, existencias, reservado,
             (existencias - reservado) AS disponible
      FROM productos WHERE activo = TRUE ORDER BY nombre LIMIT 1000`);
    res.json({ total: r.rowCount, productos: r.rows });
  } catch (e) {
    console.error('[PG inventario]', e);
    res.status(500).json({ error: 'No fue posible consultar el inventario PostgreSQL.' });
  }
});

// Venta nativa PostgreSQL, sólo para productos cuyos identificadores son numéricos.
// NO reemplaza /api/ventas: esta ruta sólo se usa tras decidir explícitamente la transición.
router.post('/ventas', ...personal, habilitado, async (req, res) => {
  const requestId = String(req.body?.request_id ?? '').trim();
  const tipoPago = String(req.body?.tipoPago ?? 'Efectivo');
  const cliente = String(req.body?.cliente ?? 'Público General').trim().slice(0, 150);
  const rawItems = req.body?.items;
  if (!requestId || requestId.length > 120) return res.status(400).json({ error: 'request_id obligatorio (máximo 120 caracteres).' });
  if (!['Efectivo', 'Tarjeta', 'Transferencia'].includes(tipoPago)) return res.status(400).json({ error: 'Forma de pago no válida.' });
  if (!Array.isArray(rawItems) || rawItems.length < 1 || rawItems.length > 100) return res.status(400).json({ error: 'Se requieren entre 1 y 100 artículos.' });

  const cantidades = new Map();
  for (const item of rawItems) {
    const id = Number(item.producto_id ?? item.product_id ?? item.id);
    const q = Number(item.cantidad ?? item.quantity);
    if (!Number.isSafeInteger(id) || id <= 0 || !Number.isFinite(q) || q <= 0 || q > 10000 || Math.abs(Math.round(q * 1000) - q * 1000) > 1e-7) {
      return res.status(400).json({ error: 'ID PostgreSQL o cantidad inválida; usa hasta tres decimales.' });
    }
    const acumulada = moneyQuantity((cantidades.get(id) || 0) + q);
    if (acumulada > 10000) return res.status(400).json({ error: 'Cantidad acumulada demasiado alta.' });
    cantidades.set(id, acumulada);
  }
  const ids = [...cantidades.keys()].sort((a, b) => a - b);
  const client = await pool.connect();
  let enTransaccion = false;
  try {
    await client.query('BEGIN'); enTransaccion = true;
    // Serializa reintentos con el mismo request_id antes de consultar/insertar.
    await client.query('SELECT pg_advisory_xact_lock(hashtextextended($1, 2026))', [requestId]);
    const previa = await client.query('SELECT * FROM ventas_pg WHERE request_id=$1', [requestId]);
    if (previa.rowCount) {
      await client.query('COMMIT'); enTransaccion = false;
      return res.status(200).json({ reutilizada: true, venta: previa.rows[0] });
    }
    // Bloqueo estable para evitar carreras entre dos cajas.
    const productos = await client.query(`SELECT id, nombre, unidad_codigo, precio_venta,
      existencias, reservado FROM productos WHERE id = ANY($1::bigint[]) AND activo = TRUE
      ORDER BY id FOR UPDATE`, [ids]);
    if (productos.rowCount !== ids.length) throw errorHttp(404, 'Uno o más productos no existen o están inactivos en PostgreSQL.');
    const detalles = [];
    let totalCentavos = 0;
    for (const p of productos.rows) {
      const q = cantidades.get(Number(p.id));
      if (p.unidad_codigo === 'pza' && !Number.isInteger(q)) throw errorHttp(400, `${p.nombre}: cantidad entera requerida.`);
      if (Number(p.existencias) - Number(p.reservado) + 1e-7 < q) throw errorHttp(409, `Stock disponible insuficiente para ${p.nombre}.`);
      const precio = Number(p.precio_venta);
      if (!Number.isFinite(precio) || precio < 0) throw errorHttp(409, `${p.nombre}: precio inválido.`);
      const subtotalCentavos = Math.round(precio * q * 100);
      totalCentavos += subtotalCentavos;
      detalles.push({ id: p.id, q, precio, subtotal: subtotalCentavos / 100 });
    }
    const venta = await client.query(`INSERT INTO ventas_pg
      (request_id, usuario_firebase, cliente, origen, tipo_pago, estatus, total, pagado_en)
      VALUES ($1,$2,$3,'Venta directa',$4,'Pagado',$5,NOW()) RETURNING *`,
      [requestId, req.user.uid, cliente || 'Público General', tipoPago, (totalCentavos / 100).toFixed(2)]);
    const ventaId = venta.rows[0].id;
    for (const d of detalles) {
      const descuento = await client.query(`UPDATE productos SET existencias=existencias-$1
        WHERE id=$2 AND existencias-reservado >= $1 RETURNING id`, [d.q, d.id]);
      if (descuento.rowCount !== 1) throw errorHttp(409, 'Las existencias cambiaron durante la venta.');
      await client.query(`INSERT INTO venta_detalles_pg
        (venta_id, producto_id, cantidad, precio_unitario, subtotal) VALUES ($1,$2,$3,$4,$5)`,
        [ventaId, d.id, d.q, d.precio.toFixed(2), d.subtotal.toFixed(2)]);
      await client.query(`INSERT INTO movimientos_inventario_pg
        (producto_id, tipo, delta_stock, delta_reservado, referencia, usuario_firebase)
        VALUES($1,'VENTA', $2, 0, $3, $4)`, [d.id, -d.q, requestId, req.user.uid]);
    }
    await client.query('COMMIT'); enTransaccion = false;
    res.status(201).json({ reutilizada: false, venta: venta.rows[0], detalles });
  } catch (e) {
    if (enTransaccion) await client.query('ROLLBACK').catch(() => {});
    console.error('[PG venta]', e.message);
    return res.status(e.status || 500).json({ error: e.status ? e.message : 'No se pudo completar la venta PostgreSQL.' });
  } finally { client.release(); }
});

function moneyQuantity(q) { return Math.round(q * 1000) / 1000; }

router.get('/ventas', ...lectura, async (req, res) => {
  try {
    const rows = await pool.query('SELECT * FROM ventas_pg ORDER BY creado_en DESC LIMIT 200');
    res.json(rows.rows);
  } catch (e) {
    console.error('[PG historial]', e.message);
    res.status(500).json({ error: 'No se pudo consultar el historial PostgreSQL.' });
  }
});

module.exports = router;
