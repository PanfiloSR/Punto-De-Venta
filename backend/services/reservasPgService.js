'use strict';
// Todas las funciones requieren un cliente pg dentro de una transacción del llamador.
// No usan MongoDB y no hacen COMMIT por cuenta propia.
const httpError = (status, mensaje) => Object.assign(new Error(mensaje), { status });
const round2 = n => Math.round((n + Number.EPSILON) * 100) / 100;
const round3 = n => Math.round(n * 1000) / 1000;

function validarItems(items) {
  if (!Array.isArray(items) || !items.length || items.length > 100) throw httpError(400, 'Agrega entre 1 y 100 artículos.');
  const amounts = new Map();
  for (const it of items) {
    const id = Number(it.producto_id ?? it.product_id ?? it.id);
    const cantidad = Number(it.cantidad ?? it.quantity);
    if (!Number.isSafeInteger(id) || id <= 0 || !Number.isFinite(cantidad) || cantidad <= 0 || cantidad > 10000 || Math.abs(cantidad * 1000 - Math.round(cantidad * 1000)) > 1e-6) {
      throw httpError(400, 'Producto o cantidad inválidos (máximo tres decimales).');
    }
    const acumulado = round3((amounts.get(id) || 0) + cantidad);
    if (acumulado > 10000) throw httpError(400, 'Cantidad total excesiva.');
    amounts.set(id, acumulado);
  }
  return amounts;
}

async function productosBloqueados(db, ids) {
  const r = await db.query(`SELECT id, nombre, unidad_codigo, existencias, reservado, precio_venta, activo
    FROM productos WHERE id=ANY($1::bigint[]) ORDER BY id FOR UPDATE`, [ids]);
  if (r.rows.length !== ids.length || r.rows.some(p => !p.activo)) throw httpError(404, 'Uno o más productos no están disponibles.');
  return r.rows;
}

async function obtenerReserva(db, id) {
  const r = await db.query('SELECT * FROM reservas_pg WHERE id=$1 FOR UPDATE', [id]);
  if (!r.rowCount) throw httpError(404, 'Solicitud PostgreSQL no encontrada.');
  return r.rows[0];
}
async function obtenerDetalles(db, id) {
  const r = await db.query(`SELECT rd.*, p.nombre, p.unidad_codigo
    FROM reserva_detalles_pg rd JOIN productos p ON p.id=rd.producto_id
    WHERE rd.reserva_id=$1 ORDER BY rd.producto_id`, [id]);
  return r.rows;
}
function validateId(value) {
  const n = Number(value);
  if (!Number.isSafeInteger(n) || n < 1) throw httpError(400, 'ID PostgreSQL inválido.');
  return n;
}
function metodoValido(value) {
  if (!['Efectivo', 'Tarjeta', 'Transferencia'].includes(value)) throw httpError(400, 'Método de pago inválido.');
  return value;
}

// Pago en linea (Stripe) confirmado para este apartado y aun no usado en una venta.
async function pagoEnLinea(db, s) {
  const t = await db.query("SELECT to_regclass('public.pagos_stripe') AS t");
  if (!t.rows[0].t) return null;
  const r = await db.query(`SELECT session_id, monto_centavos FROM pagos_stripe
    WHERE request_id=$1 AND estado='pagado' AND venta_request_id IS NULL
    ORDER BY creado_en DESC LIMIT 1 FOR UPDATE`, [`RESERVA:${s.id}`]);
  if (!r.rowCount) return null;
  if (r.rows[0].monto_centavos !== Math.round(Number(s.total) * 100)) {
    throw httpError(409, 'El monto pagado en linea no coincide con el total del apartado. Revisa el pago en Stripe.');
  }
  return r.rows[0];
}

async function crear(db, body, uid) {
  const referencia = String(body.referencia_origen ?? body.request_id ?? '').trim();
  const tipo = body.tipo;
  const nombre = String(body.cliente_nombre ?? body.cliente ?? 'Público General').trim().slice(0, 150);
  const clienteUid = String(body.cliente_uid ?? '').trim().slice(0, 150);
  const nota = String(body.nota ?? '').slice(0, 300);
  if (!referencia || referencia.length > 120) throw httpError(400, 'referencia_origen es obligatoria (máximo 120 caracteres).');
  if (!['Fiado', 'Apartado'].includes(tipo)) throw httpError(400, 'tipo debe ser Fiado o Apartado.');
  const cantidades = validarItems(body.items);
  // Un reintento con la misma referencia no crea una segunda reserva.
  await db.query('SELECT pg_advisory_xact_lock(hashtextextended($1, 2027))', [referencia]);
  const previa = await db.query('SELECT * FROM reservas_pg WHERE referencia_origen=$1', [referencia]);
  if (previa.rowCount) return { reutilizada: true, reserva: previa.rows[0] };
  const productos = await productosBloqueados(db, [...cantidades.keys()].sort((a, b) => a - b));
  const detalles = [];
  let totalCentavos = 0;
  for (const p of productos) {
    const cantidad = cantidades.get(Number(p.id));
    if (p.unidad_codigo === 'pza' && !Number.isInteger(cantidad)) throw httpError(400, `${p.nombre} requiere piezas enteras.`);
    if (Number(p.existencias) - Number(p.reservado) + 1e-7 < cantidad) throw httpError(409, `Existencias disponibles insuficientes: ${p.nombre}`);
    const precio = Number(p.precio_venta);
    if (!Number.isFinite(precio) || precio < 0) throw httpError(409, `Precio inválido: ${p.nombre}`);
    const subtotalCentavos = Math.round((precio * cantidad + Number.EPSILON) * 100);
    totalCentavos += subtotalCentavos;
    detalles.push({ id: p.id, cantidad, precio, subtotal: subtotalCentavos / 100 });
  }
  const s = await db.query(`INSERT INTO reservas_pg
    (referencia_origen,tipo,estatus,cliente_uid,cliente_nombre,usuario_firebase,total,nota)
    VALUES($1,$2,'Pendiente',$3,$4,$5,$6,$7) RETURNING *`,
    [referencia, tipo, clienteUid || null, nombre || 'Público General', uid, (totalCentavos / 100).toFixed(2), nota]);
  for (const d of detalles) await db.query(`INSERT INTO reserva_detalles_pg
    (reserva_id,producto_id,cantidad,precio_unitario,subtotal) VALUES($1,$2,$3,$4,$5)`,
    [s.rows[0].id, d.id, d.cantidad, d.precio.toFixed(2), d.subtotal.toFixed(2)]);
  return { reutilizada: false, reserva: s.rows[0], detalles };
}

async function preparar(db, id, uid) {
  const s = await obtenerReserva(db, validateId(id));
  if (s.estatus !== 'Pendiente') throw httpError(409, 'Solo se puede preparar una solicitud Pendiente.');
  const detalles = await obtenerDetalles(db, s.id);
  const productos = await productosBloqueados(db, detalles.map(d => Number(d.producto_id)));
  const byId = new Map(productos.map(p => [Number(p.id), p]));
  for (const d of detalles) {
    const p = byId.get(Number(d.producto_id));
    if (Number(p.existencias) - Number(p.reservado) + 1e-7 < Number(d.cantidad)) throw httpError(409, `Stock libre insuficiente: ${p.nombre}`);
  }
  for (const d of detalles) {
    await db.query('UPDATE productos SET reservado=reservado+$1 WHERE id=$2', [d.cantidad, d.producto_id]);
    await db.query(`INSERT INTO movimientos_inventario_pg
      (producto_id,tipo,delta_stock,delta_reservado,referencia,usuario_firebase)
      VALUES($1,'RESERVAR',0,$2,$3,$4)`, [d.producto_id, d.cantidad, s.referencia_origen, uid]);
  }
  const updated = await db.query("UPDATE reservas_pg SET estatus='Preparado', actualizado_en=NOW() WHERE id=$1 RETURNING *", [s.id]);
  return updated.rows[0];
}

async function entregar(db, id, body, uid) {
  const s = await obtenerReserva(db, validateId(id));
  if (s.estatus !== 'Preparado') throw httpError(409, 'Solo se entrega una solicitud Preparada.');
  const pagoLinea = await pagoEnLinea(db, s); // apartado ya pagado con Stripe (o null)
  const metodo = pagoLinea ? 'Tarjeta' : metodoValido(String(body.tipoPago ?? 'Efectivo'));
  const recibido = pagoLinea ? Number(s.total) : Number(body.montoRecibido);
  const fiado = s.tipo === 'Fiado';
  if (!fiado && !pagoLinea && (!Number.isFinite(recibido) || recibido < Number(s.total) - 0.001)) throw httpError(400, 'Importe recibido insuficiente.');
  const detalles = await obtenerDetalles(db, s.id);
  const productos = await productosBloqueados(db, detalles.map(d => Number(d.producto_id)));
  const byId = new Map(productos.map(p => [Number(p.id), p]));
  for (const d of detalles) {
    const p = byId.get(Number(d.producto_id));
    if (Number(p.reservado) + 1e-7 < Number(d.cantidad) || Number(p.existencias) + 1e-7 < Number(d.cantidad)) throw httpError(409, `Reserva insuficiente: ${p.nombre}`);
  }
  const requestId = `RESERVA:${s.id}`;
  if (pagoLinea) await db.query('UPDATE pagos_stripe SET venta_request_id=$2, actualizado_en=NOW() WHERE session_id=$1', [pagoLinea.session_id, requestId]);
  const v = await db.query(`INSERT INTO ventas_pg
    (request_id, usuario_firebase, cliente, origen, tipo_pago, estatus, total, pagado_en)
    VALUES ($1,$2,$3,$4,$5,$6,$7,$8) RETURNING *`,
    [requestId, uid, s.cliente_nombre, s.tipo, fiado ? 'Pendiente' : metodo,
      fiado ? 'Fiado' : 'Pagado', s.total, fiado ? null : new Date()]);
  for (const d of detalles) {
    const updated = await db.query(`UPDATE productos SET existencias=existencias-$1, reservado=reservado-$1
      WHERE id=$2 AND existencias >= $1 AND reservado >= $1 RETURNING id`, [d.cantidad, d.producto_id]);
    if (!updated.rowCount) throw httpError(409, 'Las existencias cambiaron durante la entrega.');
    await db.query(`INSERT INTO venta_detalles_pg
      (venta_id,producto_id,cantidad,precio_unitario,subtotal) VALUES($1,$2,$3,$4,$5)`,
      [v.rows[0].id, d.producto_id, d.cantidad, d.precio_unitario, d.subtotal]);
    await db.query(`INSERT INTO movimientos_inventario_pg
      (producto_id,tipo,delta_stock,delta_reservado,referencia,usuario_firebase)
      VALUES($1,'ENTREGA', $2, $2, $3, $4)`,
      [d.producto_id, -Number(d.cantidad), s.referencia_origen, uid]);
  }
  const updated = await db.query(`UPDATE reservas_pg SET estatus=$2, venta_id=$3,
    metodo_pago=$4, pagado_en=$5, actualizado_en=NOW() WHERE id=$1 RETURNING *`,
    [s.id, fiado ? 'Entregado' : 'Pagado', v.rows[0].id,
      fiado ? null : metodo, fiado ? null : new Date()]);
  return { reserva: updated.rows[0], venta: v.rows[0], cambio: fiado ? null : (metodo === 'Efectivo' ? round2(recibido - Number(s.total)) : 0) };
}

async function cancelar(db, id, uid) {
  const s = await obtenerReserva(db, validateId(id));
  if (!['Pendiente','Preparado'].includes(s.estatus)) throw httpError(409, 'No se puede cancelar una entrega o solicitud ya pagada.');
  if (await pagoEnLinea(db, s)) throw httpError(409, 'Este apartado ya fue pagado en linea. Reembolsa el pago desde el panel de Stripe antes de cancelarlo.');
  if (s.estatus === 'Preparado') {
    const detalles = await obtenerDetalles(db, s.id);
    const productos = await productosBloqueados(db, detalles.map(d => Number(d.producto_id)));
    const byId = new Map(productos.map(p => [Number(p.id), p]));
    for (const d of detalles) {
      if (Number(byId.get(Number(d.producto_id)).reservado) + 1e-7 < Number(d.cantidad)) throw httpError(409, 'Reserva insuficiente para cancelar.');
    }
    for (const d of detalles) {
      const r = await db.query('UPDATE productos SET reservado=reservado-$1 WHERE id=$2 AND reservado >= $1 RETURNING id', [d.cantidad, d.producto_id]);
      if (!r.rowCount) throw httpError(409, 'No se pudo liberar la reserva.');
      await db.query(`INSERT INTO movimientos_inventario_pg
        (producto_id,tipo,delta_stock,delta_reservado,referencia,usuario_firebase)
        VALUES($1,'LIBERAR',0,$2,$3,$4)`, [d.producto_id, -Number(d.cantidad), s.referencia_origen, uid]);
    }
  }
  const r = await db.query("UPDATE reservas_pg SET estatus='Rechazado', actualizado_en=NOW() WHERE id=$1 RETURNING *", [s.id]);
  return r.rows[0];
}

async function liquidar(db, id, body) {
  const s = await obtenerReserva(db, validateId(id));
  if (s.tipo !== 'Fiado' || s.estatus !== 'Entregado' || !s.venta_id) throw httpError(409, 'Solo se puede liquidar un fiado Entregado, una sola vez.');
  const metodo = metodoValido(String(body.tipoPago ?? 'Efectivo'));
  const recibido = Number(body.montoRecibido);
  if (!Number.isFinite(recibido) || recibido < Number(s.total) - 0.001) throw httpError(400, 'Importe recibido insuficiente.');
  // No hay UPDATE a productos aquí: el stock se descontó al entregar.
  const venta = await db.query(`UPDATE ventas_pg SET estatus='Pagado', tipo_pago=$2, pagado_en=NOW()
    WHERE id=$1 AND estatus='Fiado' RETURNING *`, [s.venta_id, metodo]);
  if (!venta.rowCount) throw httpError(409, 'La venta ya fue liquidada.');
  const result = await db.query(`UPDATE reservas_pg SET estatus='Pagado',metodo_pago=$2,
    pagado_en=NOW(),actualizado_en=NOW() WHERE id=$1 RETURNING *`, [s.id, metodo]);
  return { reserva: result.rows[0], venta: venta.rows[0], cambio: metodo === 'Efectivo' ? round2(recibido - Number(s.total)) : 0 };
}

module.exports = { crear, preparar, entregar, cancelar, liquidar, obtenerDetalles };
