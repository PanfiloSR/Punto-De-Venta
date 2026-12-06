
const express = require("express");

const router = express.Router();
const permitirRoles = require("../middleware/permitirRoles");
const lectura = permitirRoles("Administrador", "Superadministrador", "Vendedor", "Empleado", "Consultor");

const FASTAPI_URL = (
  process.env.FASTAPI_URL || "http://127.0.0.1:8000"
).replace(/\/+$/, "");

const INTERNAL_API_KEY = process.env.INTERNAL_API_KEY;

async function consultarFastAPI(ruta, usarClave = true) {
  if (usarClave && !INTERNAL_API_KEY) {
    throw new Error("Falta INTERNAL_API_KEY en el .env de Node.js");
  }

  const headers = {};

  if (usarClave) {
    headers["X-Internal-Api-Key"] = INTERNAL_API_KEY;
  }

  const respuesta = await fetch(`${FASTAPI_URL}${ruta}`, {
    method: "GET",
    headers,
    signal: AbortSignal.timeout(15000),
  });

  if (!respuesta.ok) {
    throw new Error(
      `FastAPI respondio con codigo ${respuesta.status}`
    );
  }

  return respuesta.json();
}


// Comprobar comunicacion entre microservicios
router.get("/salud", async (req, res) => {
  try {
    const datos = await consultarFastAPI("/salud", false);

    return res.json({
      exito: true,
      servicio: "Node.js conectado con FastAPI",
      fastapi: datos,
    });

  } catch (error) {
    console.error("[FastAPI - Salud]", error.message);

    return res.status(503).json({
      exito: false,
      mensaje: "No se pudo conectar con FastAPI",
    });
  }
});


// Consultar total de productos
router.get("/productos/total", ...lectura, async (req, res) => {
  try {
    const datos = await consultarFastAPI(
      "/productos/total"
    );

    return res.json(datos);

  } catch (error) {
    console.error("[FastAPI - Total]", error.message);

    return res.status(503).json({
      exito: false,
      mensaje: "No se pudo consultar el total de productos",
    });
  }
});


// Consultar catalogo de productos
router.get("/productos", ...lectura, async (req, res) => {
  try {
    const datos = await consultarFastAPI("/productos");

    return res.json(datos);

  } catch (error) {
    console.error("[FastAPI - Productos]", error.message);

    return res.status(503).json({
      exito: false,
      mensaje: "No se pudo consultar el catalogo",
    });
  }
});


module.exports = router;
