const express = require('express');
const router = express.Router();
const pool = require('../config/postgres');
const permitirRoles = require('../middleware/permitirRoles');

// Sin permisos públicos de acceso a costos / existencias detalladas.
const personal = permitirRoles('Administrador','Superadministrador','Vendedor','Empleado','Consultor');

async function consultarCatalogo(req, res) {
  try {
    const q = String(req.query.q || '').trim().slice(0,80);
    const {rows} = await pool.query(`
      SELECT p.id, p.codigo_barras, p.nombre, p.descripcion,
             c.nombre AS categoria, COALESCE(m.nombre,'') AS marca,
             p.unidad_codigo, p.precio_venta, p.existencias,
             p.stock_minimo, p.imagen_url,
             COALESCE(p.reservado,0) AS reservado
      FROM productos p
      JOIN categorias c ON c.id=p.categoria_id
      LEFT JOIN marcas m ON m.id=p.marca_id
      WHERE p.activo=TRUE
        AND ($1='' OR p.nombre ILIKE '%'||$1||'%'
          OR p.codigo_barras ILIKE '%'||$1||'%'
          OR COALESCE(m.nombre,'') ILIKE '%'||$1||'%')
      ORDER BY p.nombre ASC LIMIT 500`,[q]);
    return res.json({exito:true,total:rows.length,productos:rows});
  } catch(e) {
    console.error('[Postgres/catalogo]',e.message);
    return res.status(500).json({exito:false,error:'No se pudo consultar PostgreSQL.'});
  }
}

router.get('/productos',...personal,consultarCatalogo);
router.get('/catalogo',...personal,consultarCatalogo);

// Información de preparación; el cobro por PostgreSQL aún NO está habilitado.
router.get('/estado-migracion', ...permitirRoles('Administrador','Superadministrador'),async(req,res)=>{
  try {
    const [productos,mapa,ventas] = await Promise.all([
      pool.query('SELECT COUNT(*)::integer AS cantidad FROM productos'),
      pool.query('SELECT COUNT(*)::integer AS cantidad FROM mapa_productos_mongo_pg'),
      pool.query('SELECT COUNT(*)::integer AS cantidad FROM ventas_pg')
    ]);
    return res.json({
      productosPostgres:productos.rows[0].cantidad,
      productosMapeadosDesdeMongo:mapa.rows[0].cantidad,
      ventasRegistradasPostgres:ventas.rows[0].cantidad,
      fase:'PREPARACION',
      ventasHabilitadas:false,
      advertencia:'Ventas, fiados y apartados siguen operando en MongoDB.'
    });
  } catch(e) {
    console.error('[Postgres/estado]',e.message);
    return res.status(500).json({error:'No se pudo obtener el estado. Ejecuta el SQL de preparación.'});
  }
});

module.exports=router;
