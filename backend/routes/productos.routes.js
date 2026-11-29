const express = require('express');
const router = express.Router();
const mongoose = require('mongoose'); // 👈 esta línea faltaba
const verificarJWT = require('../middleware/verificarJWT');
const Product = require('../models/Product');
const permitirRoles = require('../middleware/permitirRoles');


// Las imagenes son JPEG/PNG/WebP comprimidas por Flutter (o URL HTTPS).
// Para este prototipo se guardan en el campo image del producto en MongoDB.
function validarImagen(image) {
  if (image === undefined || image === null || image === '') return true;
  if (typeof image !== 'string') return false;
  if (/^https:\/\/[^\s]+$/i.test(image) && image.length <= 2048) return true;
  const match = image.match(/^data:image\/(jpeg|png|webp);base64,([A-Za-z0-9+/]+={0,2})$/);
  if (!match) return false;
  return Buffer.byteLength(match[2], 'base64') <= 350 * 1024;
}

// Los clientes solo acceden por /cliente/catalogo (sin costos ni escritura).
router.use((req,res,next)=>{
  const roles = req.method === 'GET' ? ['Administrador','Superadministrador','Vendedor','Empleado','Consultor'] :
    (req.method === 'PATCH' && req.path.endsWith('/vender')) ? ['Administrador','Superadministrador','Vendedor','Empleado'] : ['Administrador','Superadministrador'];
  const guards = permitirRoles(...roles);
  guards[0](req,res,()=>guards[1](req,res,next));
});

router.get('/', verificarJWT, async (req, res) => {
  try {
    const productos = await Product.find().populate('provider_id');
    res.status(200).json(productos);
  } catch (error) {
    res.status(500).json({ error: "Error al obtener productos" });
  }
});

router.post('/', verificarJWT, async (req, res) => {
  try {
    if (!validarImagen(req.body?.image)) return res.status(400).json({error:'Imagen invalida: usa JPG/PNG/WebP de hasta 350 KB o una URL HTTPS.'});
    const {reserved_stock, ...datos} = req.body;
    const nuevoProducto = new Product(datos);
    await nuevoProducto.save();
    res.status(201).json({ mensaje: "Producto creado con éxito", producto: nuevoProducto });
  } catch (error) {
    res.status(400).json({ error: "Error al crear el producto", detalle: error.message });
  }
});

router.put('/:id', verificarJWT, async (req, res) => {
  try {
    if (!validarImagen(req.body?.image)) return res.status(400).json({error:'Imagen invalida: usa JPG/PNG/WebP de hasta 350 KB o una URL HTTPS.'});
    const idLimpio = req.params.id.trim();
    const {reserved_stock, ...datos} = req.body;
    if(datos.stock !== undefined){
      const original = await Product.findById(idLimpio);
      if(original && Number(datos.stock) < Number(original.reserved_stock || 0)) return res.status(409).json({error:'El stock no puede ser menor que las unidades reservadas.'});
    }
    const productoActualizado = await Product.findByIdAndUpdate(idLimpio, datos, { new: true });
    if (!productoActualizado) return res.status(404).json({ error: "Producto no encontrado" });
    res.status(200).json({ mensaje: "Producto actualizado", producto: productoActualizado });
  } catch (error) {
    res.status(400).json({ error: "Error al actualizar", detalle: error.message });
  }
});

router.patch('/:id/vender', verificarJWT, async (req, res) => {
  try {
    const idLimpio = req.params.id.trim();
    const cantidadAVender = parseFloat(req.body.cantidad);

    if (isNaN(cantidadAVender) || cantidadAVender <= 0) {
      return res.status(400).json({ error: "Cantidad de venta no válida" });
    }

    const producto = await Product.findById(idLimpio);
    if (!producto) return res.status(404).json({ error: "Producto no encontrado" });

    const stockActual = parseFloat(producto.stock.toString());
    if (stockActual - Number(producto.reserved_stock || 0) < cantidadAVender) {
      return res.status(400).json({ error: "No hay suficiente stock disponible" });
    }

    producto.stock = mongoose.Types.Decimal128.fromString((stockActual - cantidadAVender).toString());
    await producto.save();

    res.status(200).json({ mensaje: "Venta realizada con éxito", producto });
  } catch (error) {
    res.status(500).json({ error: "Error al procesar la venta", detalle: error.message });
  }
});

router.delete('/:id', verificarJWT, async (req, res) => {
  try {
    const idLimpio = req.params.id.trim();
    const eliminado = await Product.findByIdAndDelete(idLimpio);
    if (!eliminado) return res.status(404).json({ error: "Producto no encontrado" });
    res.status(200).json({ mensaje: "Producto eliminado correctamente" });
  } catch (error) {
    res.status(400).json({ error: "Error al eliminar", detalle: error.message });
  }
});

module.exports = router;