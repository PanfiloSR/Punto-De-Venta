class ErrorVenta extends Error {
  constructor(status, mensaje) { super(mensaje); this.status = status; }
}
function numeroPositivo(valor, campo, decimales = 3) {
  const n = Number(valor);
  if (!Number.isFinite(n) || n <= 0 || Math.round(n * 10 ** decimales) / 10 ** decimales !== n) {
    throw new ErrorVenta(400, `${campo} debe ser positivo y tener máximo ${decimales} decimales.`);
  }
  return n;
}
function prepararItems(items) {
  if (!Array.isArray(items) || !items.length || items.length > 100) {
    throw new ErrorVenta(400, 'La venta debe contener entre 1 y 100 productos.');
  }
  const ids = new Set();
  return items.map(item => {
    const id = String(item.product_id || item.id || item._id || '');
    if (!/^[a-fA-F0-9]{24}$/.test(id)) throw new ErrorVenta(400, 'ID de producto inválido.');
    if (ids.has(id)) throw new ErrorVenta(400, 'El mismo producto aparece dos veces en el ticket.');
    ids.add(id);
    return { id, quantity: numeroPositivo(item.quantity ?? item.cantidad, 'La cantidad'),
      precioCliente: Number(item.price ?? item.precio) };
  });
}
function validarTipo(tipoPago, estatus) {
  if (!['Efectivo', 'Tarjeta', 'Transferencia'].includes(tipoPago)) {
    throw new ErrorVenta(400, 'Tipo de pago no válido.');
  }
  if (!['Pagado', 'Fiado', 'Apartado'].includes(estatus)) {
    throw new ErrorVenta(400, 'Estatus de venta no válido.');
  }
}
module.exports = { ErrorVenta, prepararItems, numeroPositivo, validarTipo };
