'use strict';
const Provider = require('../models/Provider');
const {proveedorMongoId} = require('./b3CamposProducto');
// PostgreSQL guarda la relación del producto; MongoDB sigue administrando los proveedores.
// Un proveedor se refleja en PostgreSQL solo si está registrado en MongoDB.
async function resolverProveedor(db, valor, anterior=null) {
  const mongoId=proveedorMongoId(valor,anterior);
  if (mongoId===null) return null;
  if (valor===undefined) return anterior; // Si el formulario omite el campo, conservar el FK existente
  const prov=await Provider.findById(mongoId).lean();
  if(!prov) throw Object.assign(new Error('Proveedor no encontrado en MongoDB.'), {status:404});
  const result=await db.query(`INSERT INTO proveedores_catalogo_pg
  (mongo_id,nombre,contacto,telefono,correo,actualizado_en)
  VALUES($1,$2,$3,$4,$5,NOW())
  ON CONFLICT(mongo_id) DO UPDATE SET
   nombre=EXCLUDED.nombre,contacto=EXCLUDED.contacto,telefono=EXCLUDED.telefono,
   correo=EXCLUDED.correo,actualizado_en=NOW()
  RETURNING id`,[mongoId,String(prov.name||'').slice(0,200),String(prov.contact_name||'').slice(0,200),String(prov.phone||'').slice(0,60),String(prov.email||'').slice(0,254)]);
  return result.rows[0].id;
}
module.exports={resolverProveedor};
