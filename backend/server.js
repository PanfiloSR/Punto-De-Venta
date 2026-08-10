require('dotenv').config();
const express = require('express');
const cors = require('cors');
const connectDB = require('./config/db');

const productosRoutes = require('./routes/productos.routes');
const proveedoresRoutes = require('./routes/proveedores.routes');
const usuariosRoutes = require('./routes/usuarios.routes');
const ventasRoutes = require('./routes/sales.routes');

const app = express();

app.use(express.json());
app.use(cors());

// Conectar a la base de datos
connectDB();

app.get('/', (req, res) => {
  res.status(200).json({
    status: "Online",
    message: "Backend de servicios está corriendo con éxito",
    timestamp: new Date(),
  });
});

app.use('/productos', productosRoutes);
app.use('/proveedores', proveedoresRoutes);
app.use('/usuarios', usuariosRoutes);

// Usar el puerto dinamico asignado por el servidor de hosting o el 3000 por defecto
const PORT = process.env.PORT || 3000;
app.listen(PORT, () => {
  console.log(`=================================================`);
  console.log(`Servidor API REST activo en el puerto: ${PORT}`);
  console.log(`=================================================`);
});