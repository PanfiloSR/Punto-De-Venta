const express = require('express');
const router = express.Router();
const permitirRoles = require('../middleware/permitirRoles');
router.use(permitirRoles('Administrador','Superadministrador'));
const verificarJWT = require('../middleware/verificarJWT');
const Provider = require('../models/Provider');

router.get('/', verificarJWT, async (req, res) => {
  const proveedores = await Provider.find();
  res.status(200).json(proveedores);
});

router.post('/', verificarJWT, async (req, res) => {
  try {
    const nuevo = new Provider(req.body);
    await nuevo.save();
    res.status(201).json({ mensaje: "Proveedor creado", proveedor: nuevo });
  } catch (error) {
    res.status(400).json({ error: "Error al crear proveedor", detalle: error.message });
  }
});

router.put('/:id', verificarJWT, async (req, res) => {
  const actualizado = await Provider.findByIdAndUpdate(req.params.id.trim(), req.body, { new: true });
  if (!actualizado) return res.status(404).json({ error: "Proveedor no encontrado" });
  res.status(200).json({ mensaje: "Proveedor actualizado", proveedor: actualizado });
});

router.delete('/:id', verificarJWT, async (req, res) => {
  const eliminado = await Provider.findByIdAndDelete(req.params.id.trim());
  if (!eliminado) return res.status(404).json({ error: "Proveedor no encontrado" });
  res.status(200).json({ mensaje: "Proveedor eliminado" });
});

module.exports = router;