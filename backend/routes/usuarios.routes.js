const express = require('express');
const router = express.Router();
const verificarJWT = require('../middleware/verificarJWT');
const User = require('../models/User');
const permitirRoles = require('../middleware/permitirRoles');
require('../models/Role');

// Trae el perfil del usuario autenticado actualmente
router.get('/me', verificarJWT, async (req, res) => {
  const user = await User.findOne({ firebase_uid: req.user.uid }).populate('role_id');
  if (!user) return res.status(404).json({ error: "Perfil no registrado en la app" });
  res.status(200).json(user);
});

// Configuración compartida de la geocerca, antes de las rutas genéricas de usuarios.
const { servicio, crearHandlers } = require('../services/geocercaConfig');
const geocerca = crearHandlers(servicio());
router.get('/geocerca', ...permitirRoles('Administrador','Superadministrador','Vendedor','Empleado'), geocerca.obtener);
router.put('/geocerca', ...permitirRoles('Administrador','Superadministrador'), geocerca.guardar);
router.get('/geocerca/estado', ...permitirRoles('Administrador','Superadministrador'), geocerca.estado);
router.put('/geocerca/estado', ...permitirRoles('Administrador','Superadministrador'), geocerca.cambiarEstado);

router.use(permitirRoles('Administrador','Superadministrador'));

// Lista todos los usuarios registrados en la app (para la pantalla de administración)
router.get('/', verificarJWT, async (req, res) => {
  try {
    const usuarios = await User.find().populate('role_id');
    res.status(200).json(usuarios);
  } catch (error) {
    res.status(500).json({ error: "Error al obtener usuarios" });
  }
});

router.post('/', verificarJWT, async (req, res) => {
  try {
    const nuevo = new User({ ...req.body, firebase_uid: req.user.uid });
    await nuevo.save();
    res.status(201).json({ mensaje: "Usuario registrado", usuario: nuevo });
  } catch (error) {
    res.status(400).json({ error: "Error al registrar usuario", detalle: error.message });
  }
});

// Edita nombre/rol de un usuario ya existente
router.put('/:id', verificarJWT, async (req, res) => {
  try {
    const { name, role_id } = req.body;
    const actualizado = await User.findByIdAndUpdate(
      req.params.id.trim(),
      { name, role_id },
      { new: true }
    ).populate('role_id');
    if (!actualizado) return res.status(404).json({ error: "Usuario no encontrado" });
    res.status(200).json({ mensaje: "Usuario actualizado", usuario: actualizado });
  } catch (error) {
    res.status(400).json({ error: "Error al actualizar", detalle: error.message });
  }
});

module.exports = router;