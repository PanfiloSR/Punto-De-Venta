const express = require("express");
const router = express.Router();
const pool = require("../config/postgres");

// Obtener todos los productos de PostgreSQL
router.get("/productos", async (req, res) => {
  try {
    const resultado = await pool.query(
      "SELECT * FROM productos ORDER BY id LIMIT 200",
    );

    return res.status(200).json({
      exito: true,
      total: resultado.rows.length,
      productos: resultado.rows,
    });
  } catch (error) {
    console.error("Error al consultar PostgreSQL:", error.message);

    return res.status(500).json({
      exito: false,
      mensaje: "No se pudo obtener el catálogo de PostgreSQL",
    });
  }
});

module.exports = router;
