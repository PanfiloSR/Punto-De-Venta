const express = require('express');
const router = express.Router();
const verificarJWT = require('../middleware/verificarJWT');
const Sale = require('../models/Sale');

// GET /api/ventas - Obtener todas las ventas registradas
router.get('/', verificarJWT, async (req, res) => {
  try {
    const ventas = await Sale.find()
      .populate('user_id', 'name username email') // Trae los datos del usuario que vendió
      .sort({ createdAt: -1 });

    res.status(200).json(ventas);
  } catch (error) {
    res.status(500).json({ error: "Error al obtener historial de ventas", detalle: error.message });
  }
});

// POST /api/ventas - Registrar una nueva venta
router.post('/', verificarJWT, async (req, res) => {
  try {
    const nuevaVenta = new Sale({
      ...req.body,
      user_id: req.usuario.id // ID extraído del token JWT
    });

    await nuevaVenta.save();
    res.status(201).json({ mensaje: "Venta registrada con éxito", venta: nuevaVenta });
  } catch (error) {
    res.status(400).json({ error: "Error al registrar la venta", detalle: error.message });
  }
});

module.exports = router;