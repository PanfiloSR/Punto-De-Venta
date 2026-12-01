'use strict';
const express = require('express');
const permitirRoles = require('../middleware/permitirRoles');
const { consultar } = require('../services/openFoodFacts');

const router = express.Router();

// Solo quien puede dar de alta productos (mismo criterio que POST /api/products).
// permitirRoles devuelve [verificarJWT, comprobarRol]; por eso se usa el spread (...).
const soloAdmin = permitirRoles('Administrador', 'Superadministrador');

// GET /api/openfoodfacts/:codigo
router.get('/:codigo', ...soloAdmin, async (req, res) => {
  try {
    res.json(await consultar(req.params.codigo));
  } catch (e) {
    if (e.status) return res.status(e.status).json({ error: e.message });
    console.error('[OpenFoodFacts]', e.message);
    res.status(500).json({ error: 'No fue posible consultar Open Food Facts.' });
  }
});

module.exports = router;