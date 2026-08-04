require('dotenv').config();
const express = require('express');
const cors = require('cors');
const connectDB = require('./config/db');

const productosRoutes = require('./routes/productos.routes');
const proveedoresRoutes = require('./routes/proveedores.routes');
const usuariosRoutes = require('./routes/usuarios.routes');

const app = express();

app.use(express.json());
app.use(cors());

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

connectDB();

const PORT = 3000;
app.listen(PORT, () => {
  console.log(`=================================================`);
  console.log(`Servidor API REST activo en: http://localhost:${PORT}`);
  console.log(`=================================================`);
});