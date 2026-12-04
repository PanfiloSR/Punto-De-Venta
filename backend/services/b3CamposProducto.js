'use strict';
// Normaliza solo metadatos de caducidad; no afecta precios, stock ni ventas.
function fechaCaducidad(valor, anterior = null) {
  if (valor === undefined) return anterior;
  if (valor === null || valor === '') return null;
  if (typeof valor !== 'string') throw Object.assign(new Error('Fecha de caducidad inválida.'), {status:400});
  const fecha = valor.slice(0,10);
  const match = /^(\d{4})-(\d{2})-(\d{2})$/.exec(fecha);
  const error = () => {throw Object.assign(new Error('Fecha de caducidad inválida. Usa YYYY-MM-DD.'), {status:400});};
  if (!match || !(valor.length === 10 || /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}/.test(valor))) error();
  const year=Number(match[1]), month=Number(match[2]), day=Number(match[3]);
  const d = new Date(Date.UTC(year,month-1,day));
  if (year<1900 || d.getUTCFullYear()!==year || d.getUTCMonth()!==month-1 || d.getUTCDate()!==day) error();
  return fecha;
}
function susceptibleMerma(valor, anterior=false) {
  if (valor === undefined) return anterior === true;
  if (typeof valor !== 'boolean') throw Object.assign(new Error('Susceptible a merma debe ser verdadero o falso.'), {status:400});
  return valor;
}
function proveedorMongoId(valor, anterior=null) {
  if (valor === undefined) return anterior;
  if (valor === null || valor === '') return null;
  if (typeof valor !== 'string' || !/^[a-f0-9]{24}$/i.test(valor)) {
    throw Object.assign(new Error('Proveedor inválido.'), {status:400});
  }
  return valor.toLowerCase();
}
module.exports={fechaCaducidad,susceptibleMerma,proveedorMongoId};
