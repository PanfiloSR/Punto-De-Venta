'use strict';

/**
 * Transforma el resultado confirmado de PostgreSQL en un documento MongoDB.
 * No consulta ni modifica existencias. No acepta precios enviados por Flutter.
 */
function documentoVentaDesdePG(fila) {
  if (!fila || fila.id == null || !String(fila.request_id || '').trim()) {
    throw new Error('Venta PostgreSQL sin identificador o request_id.');
  }
  if (fila.origen !== 'Venta directa' || fila.estatus !== 'Pagado') {
    throw new Error('Solo se proyectan ventas directas confirmadas.');
  }
  const productos = typeof fila.items === 'string'
    ? JSON.parse(fila.items) : fila.items;
  if (!Array.isArray(productos) || productos.length === 0) {
    throw new Error(`La venta PG ${fila.id} no tiene renglones de detalle.`);
  }
  const fecha = new Date(fila.creado_en);
  if (!Number.isFinite(fecha.getTime())) {
    throw new Error(`Fecha inválida en la venta PG ${fila.id}.`);
  }
  const vendedor = String(fila.usuario_firebase || '').trim();
  if (!vendedor) {
    throw new Error(`La venta PG ${fila.id} no tiene vendedor Firebase.`);
  }
  const total = Number(fila.total);
  if (!Number.isFinite(total) || total < 0) {
    throw new Error(`Total inválido en la venta PG ${fila.id}.`);
  }
  const items = productos.map(x => {
    const precio = Number(x.price);
    const cantidad = Number(x.quantity);
    const subtotal = Number(x.total);
    if (!Number.isFinite(precio) || !Number.isFinite(cantidad) || cantidad <= 0 || !Number.isFinite(subtotal)) {
      throw new Error(`Detalle inválido en la venta PG ${fila.id}.`);
    }
    return {
      product_id: String(x.product_id),
      name: String(x.name || 'Producto'),
      price: precio,
      quantity: cantidad,
      total: subtotal,
      purchase_unit_price: null
    };
  });

  return {
    // Mismo request_id que la venta PostgreSQL: llave de deduplicación.
    request_id: String(fila.request_id).trim(),
    pg_venta_id: String(fila.id),
    sincronizado_desde: 'PostgreSQL',
    user_id: vendedor,
    vendedor_uid: vendedor,
    cliente: String(fila.cliente || 'Público General'),
    origen: 'Venta directa',
    tipoPago: String(fila.tipo_pago || 'Efectivo'),
    estatus: 'Pagado',
    fechaPago: fila.pagado_en ? new Date(fila.pagado_en) : fecha,
    total,
    items,
    createdAt: fecha,
    updatedAt: fecha
  };
}

module.exports = { documentoVentaDesdePG };
