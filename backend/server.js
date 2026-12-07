
require("dotenv").config();

const express = require("express");
const cors = require("cors");
const connectDB = require("./config/db");

// ==========================================
// RUTAS EXISTENTES
// ==========================================

const productosRoutes = require("./routes/productos.routes");
const proveedoresRoutes = require("./routes/proveedores.routes");
const usuariosRoutes = require("./routes/usuarios.routes");
const ventasRoutes = require("./routes/sales.routes");
const clienteRoutes = require("./routes/cliente.routes");
const solicitudesRoutes = require("./routes/solicitudes.routes");
const tiendaRoutes = require("./routes/tienda.routes");
const postgresRoutes = require("./routes/postgres.routes");

// ==========================================
// MICROSERVICIO PYTHON / FASTAPI
// ==========================================

const fastapiRoutes = require("./routes/fastapi.routes");
const pagosRoutes = require("./routes/pagos.routes");

// Nueva busqueda inteligente SOA
const busquedaSemanticaRoutes = require(
  "./routes/busquedaSemanticaSOA.routes"
);

// ==========================================
// RUTAS DEL CORTE POSTGRESQL
// ==========================================

const pgProductos = require(
  "./routes/pgCorteProductos.routes"
);

const pgVentas = require(
  "./routes/pgCorteVentas.routes"
);

const pgSolicitudes = require(
  "./routes/pgCorteSolicitudes.routes"
);

const pgPublico = require(
  "./routes/pgCortePublico.routes"
);

const pgBusqueda = require(
  "./routes/pgCorteBusqueda.routes"
);

const pgReportes = require(
  "./routes/pgCorteReportes.routes"
);

// ==========================================
// CREAR SERVIDOR EXPRESS
// ==========================================

const app = express();
app.set('trust proxy', 1);


// Configuracion general
app.use(cors());
// Stripe necesita el cuerpo CRUDO para verificar la firma: va ANTES de express.json
app.post("/api/pagos/webhook", express.raw({ type: "application/json" }), pagosRoutes.webhook);
app.use(express.json({ limit: "850kb" }));

// ==========================================
// CONTROL DEL CORTE POSTGRESQL
// ==========================================

const cortePG =
  process.env.PG_CORTE_HABILITADO === "true";

if (
  cortePG &&
  (
    process.env.PG_OPERACIONES_HABILITADAS === "true" ||
    process.env.PG_RESERVAS_HABILITADAS === "true"
  )
) {
  throw new Error(
    "En modo corte usa solamente " +
    "PG_CORTE_HABILITADO=true. " +
    "Desactiva las operaciones paralelas."
  );
}

// ==========================================
// CONEXION MONGODB ATLAS
// ==========================================

connectDB();

// ==========================================
// ESTADO GENERAL DEL BACKEND
// ==========================================

app.get("/", (req, res) => {
  res.status(200).json({
    status: "Online",
    message: "Backend de servicios está corriendo con éxito",
    timestamp: new Date(),
    servicios: {
      nodejs: "activo",
      fastapi: process.env.FASTAPI_URL
        ? "configurado"
        : "sin configurar",
      postgres: cortePG
        ? "modo corte activado"
        : "modo corte desactivado",
    },
  });
});

// ==========================================
// POSTGRESQL / SUPABASE
// ==========================================

app.use("/api/postgres", postgresRoutes);

app.use(
  "/api/postgres/compat",
  require("./routes/postgres.compat.routes")
);

// Operaciones PostgreSQL paralelas
app.use(
  "/api/postgres/operaciones",
  require("./routes/postgres.operaciones.routes")
);

// Fiados y apartados PostgreSQL
app.use(
  "/api/postgres/reservas",
  require("./routes/postgres.reservas.routes")
);

// ==========================================
// COMUNICACION NODE.JS -> FASTAPI
// ==========================================

app.use("/api/fastapi", fastapiRoutes);
app.use('/api/agente', require('./routes/agente.routes'));
app.use('/api/seguridad', require('./routes/seguridad.routes'));
app.use('/api/pagos', pagosRoutes.router);
app.use('/api/openfoodfacts', require('./routes/openfoodfacts.routes'));


// ==========================================
// NUEVA BUSQUEDA INTELIGENTE SOA
// ==========================================

// Flutter: busqueda inteligente administrativa
// POST /api/solicitudes/busqueda-personal

app.use(
  "/api/solicitudes",
  busquedaSemanticaRoutes
);

// Flutter: chatbot de clientes
// POST /cliente/chat

app.use(
  "/cliente",
  busquedaSemanticaRoutes
);

// ==========================================
// RUTAS DE CORTE POSTGRESQL
// ==========================================

if (cortePG) {

  // Catalogo publico
  app.use("/tienda", pgPublico);

  // Catalogo autenticado para clientes
  app.use("/cliente", (req, res, next) => {

    if (
      req.method === "GET" &&
      (
        req.path === "/catalogo" ||
        req.path === "/categorias"
      )
    ) {

      const middlewares = require(
        "./middleware/permitirRoles"
      )(
        "Cliente",
        "Administrador",
        "Superadministrador",
        "Vendedor",
        "Empleado",
        "Consultor"
      );

      return middlewares[0](req, res, () => {
        middlewares[1](req, res, () => {
          pgPublico(req, res, next);
        });
      });
    }

    next();
  });

  // Busqueda y solicitudes PostgreSQL
  app.use("/api/solicitudes", pgBusqueda);

  // Productos PostgreSQL
  app.use("/api/products", pgProductos);
  app.use("/productos", pgProductos);

  // Ventas PostgreSQL
  app.use("/api/ventas", pgVentas);

  // Reportes PostgreSQL
  app.use("/api/reportes", pgReportes);

  // Fiados y apartados PostgreSQL
  app.use("/api/solicitudes", pgSolicitudes);
}

// ==========================================
// RUTAS DEL CLIENTE
// ==========================================

// Registro, perfil e historial existente
app.use("/cliente", clienteRoutes);

// ==========================================
// SOLICITUDES
// ==========================================

if (!cortePG) {

  app.use(
    "/api/solicitudes",
    solicitudesRoutes
  );

} else {

  app.use("/api/solicitudes", (req, res, next) => {

    if (req.path === "/chat-historial") {
      return solicitudesRoutes(req, res, next);
    }

    return res.status(405).json({
      error:
        "Operacion heredada deshabilitada " +
        "durante el corte PostgreSQL.",
    });
  });
}

// ==========================================
// TIENDA Y PRODUCTOS MONGODB
// ==========================================

if (!cortePG) {

  app.use("/tienda", tiendaRoutes);

  app.use(
    "/api/products",
    productosRoutes
  );

  app.use(
    "/productos",
    productosRoutes
  );
}

// ==========================================
// PROVEEDORES Y USUARIOS
// ==========================================

app.use(
  "/proveedores",
  proveedoresRoutes
);

app.use(
  "/usuarios",
  usuariosRoutes
);

// ==========================================
// VENTAS Y REPORTES MONGODB
// ==========================================

if (!cortePG) {

  app.use(
    "/api/ventas",
    ventasRoutes
  );

  app.use(
    "/api/reportes",
    require("./routes/reportes.routes")
  );
}

// ==========================================
// INICIAR SERVIDOR
// ==========================================

const PORT = process.env.PORT || 3000;

app.listen(PORT, (err) => {
  if (err) {
    console.error(`No se pudo iniciar en el puerto ${PORT}: ${err.message}`);
    process.exit(1);
  }


  console.log(
    "================================================="
  );

  console.log(
    `Servidor API REST activo en el puerto: ${PORT}`
  );

  console.log(
    `Modo PostgreSQL: ${
      cortePG ? "ACTIVADO" : "DESACTIVADO"
    }`
  );

  console.log(
    "Busqueda inteligente SOA: REGISTRADA"
  );

  console.log(
    `FastAPI URL: ${
      process.env.FASTAPI_URL ||
      "http://127.0.0.1:8000"
    }`
  );

  console.log(
    "================================================="
  );
});
