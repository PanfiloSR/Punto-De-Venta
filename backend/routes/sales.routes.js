const express = require('express');
const router = express.Router();
const Sale = require('../models/Sale');
const mongoose = require('mongoose');
const verificarJWT = require('../middleware/verificarJWT')

// GET /api/ventas - Obtener lista de ventas
router.get('/', verificarJWT, async (req, res) => {
  try {
    const ventas = await Sale.find().sort({ createdAt: -1 });
    res.json(ventas);
  } catch (error) {
    res.status(500).json({ mensaje: 'Error al obtener las ventas', error: error.message });
  }
});

// POST /api/ventas - Registrar nueva venta
router.post('/', verificarJWT, async (req, res) => {
  try {
    const { cliente, tipoPago, estatus, total, items } = req.body;

    const itemsNormalizados = (items || []).map(item => ({
      product_id: item.product_id || item.id || item._id || item.productId,
      name: item.name || item.nombre || 'Producto',
      price: Number(item.price || item.precio || 0),
      quantity: Number(item.quantity || item.cantidad || 1),
      total: Number(item.total || 0)
    }));

    const estatusValido = ['Pagado', 'Fiado', 'Apartado'].includes(estatus) ? estatus : 'Pagado';
    const tipoPagoValido = ['Efectivo', 'Transferencia'].includes(tipoPago) ? tipoPago : 'Efectivo';

    const nuevaVenta = new Sale({
      user_id: req.user ? req.user.uid : 'sin_id',
      cliente: cliente || 'Público General',
      tipoPago: tipoPagoValido,
      estatus: estatusValido,
      total: Number(total),
      items: itemsNormalizados
    });

    const ventaGuardada = await nuevaVenta.save();
    res.status(201).json(ventaGuardada);
  } catch (error) {
    res.status(500).json({ mensaje: 'Error al registrar la venta', error: error.message });
  }
});

// PATCH /api/ventas/:id/pagar - Liquidar una venta pendiente (Fiado / Apartado)
router.patch('/:id/pagar', verificarJWT, async (req, res) => {
  try {
    const { id } = req.params;
    const { tipoPago } = req.body;

    const tipoPagoValido = ['Efectivo', 'Transferencia'].includes(tipoPago) ? tipoPago : 'Efectivo';

    const ventaActualizada = await Sale.findByIdAndUpdate(
      id,
      {
        estatus: 'Pagado',
        tipoPago: tipoPagoValido
      },
      { new: true }
    );

    if (!ventaActualizada) {
      return res.status(404).json({ mensaje: 'Venta no encontrada' });
    }

    res.json({ mensaje: 'Venta liquidada con éxito', venta: ventaActualizada });
  } catch (error) {
    res.status(500).json({ mensaje: 'Error al actualizar la venta', error: error.message });
  }
});

module.exports = router;