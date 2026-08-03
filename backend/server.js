require('dotenv').config();
const express = require('express');
const mongoose = require('mongoose');
const cors = require('cors');
const { initializeApp, cert } = require('firebase-admin/app');
const { getAuth } = require('firebase-admin/auth');
const serviceAccount = require('./serviceAccountKey.json');

initializeApp({
    credential: cert(serviceAccount),
});

const auth = getAuth();

const app = express();

app.use(express.json());
app.use(cors());

// ==========================================
// 🛡️ MIDDLEWARE DE VALIDACIÓN DE JWT (verificación real contra Firebase)
// ==========================================
const verificarJWT = async (req, res, next) => {
    const authHeader = req.headers['authorization'];

    if (!authHeader || !authHeader.startsWith('Bearer ')) {
        console.log("❌ [Seguridad] Intento de acceso denegado: Token JWT ausente.");
        return res.status(401).json({
            error: "Acceso no autorizado",
            detalle: "Se requiere un token JWT firmado por Firebase para consumir este servicio."
        });
    }

    const token = authHeader.split(' ')[1];

    try {
        const decodedToken = await auth.verifyIdToken(token);
        console.log(`✅ [Seguridad] Token verificado correctamente para: ${decodedToken.email || decodedToken.uid}`);
        req.user = { email: decodedToken.email, uid: decodedToken.uid };
        next();
    } catch (error) {
        // ⚠️ AQUÍ VERÁS EL MOTIVO EXACTO EN TU TERMINAL DE NODE:
        console.log("❌ [Seguridad] Error detallado de Firebase Admin:");
        console.log("👉 Código de Error:", error.code);
        console.log("👉 Mensaje:", error.message);

        return res.status(401).json({
            error: "Token inválido o expirado",
            detalle: error.message
        });
    }
};

// ==========================================
// 1. MODELO DE DATOS EN BD NO RELACIONAL
// ==========================================
const ProductSchema = new mongoose.Schema({
    name: { type: String, required: true },
    brand: { type: String, required: true },
    description: String,
    sale_price: { type: Number, default: 0 },
    purchase_price: { type: Number, default: 0 },
    stock: { type: Number, default: 0 },
    image_url: String,
    category_id: { type: Number, default: 1 },
    provider_id: { type: Number, default: 1 }
}, { timestamps: true });

const Product = mongoose.model('Product', ProductSchema, 'products');

// ==========================================
// 2. RUTA RAÍZ - PANTALLA DE TEST
// ==========================================
app.get('/', (req, res) => {
    res.status(200).json({
        status: "Online",
        message: "Backend de servicios está corriendo con éxito",
        database_connected: mongoose.connection.readyState === 1 ? "Conectado a MongoDB" : "Desconectado",
        timestamp: new Date(),
        author: "Enrique"
    });
});

// ==========================================
// 3. MÓDULO DE PRODUCTOS
// ==========================================

app.get('/productos', verificarJWT, async (req, res) => {
    try {
        const productos = await Product.find();
        res.status(200).json(productos);
    } catch (error) {
        res.status(500).json({ error: "Error al obtener productos" });
    }
});

app.post('/productos', verificarJWT, async (req, res) => {
    try {
        const nuevoProducto = new Product(req.body);
        await nuevoProducto.save();
        res.status(201).json({ mensaje: "Producto creado con éxito", producto: nuevoProducto });
    } catch (error) {
        res.status(400).json({ error: "Error al crear el producto", detalle: error.message });
    }
});

app.put('/productos/:id', verificarJWT, async (req, res) => {
    try {
        const idLimpio = req.params.id.trim();
        const productoActualizado = await Product.findByIdAndUpdate(idLimpio, req.body, { new: true });
        if (!productoActualizado) return res.status(404).json({ error: "Producto no encontrado" });
        res.status(200).json({ mensaje: "Producto actualizado", producto: productoActualizado });
    } catch (error) {
        res.status(400).json({ error: "Error al actualizar", detalle: error.message });
    }
});

app.patch('/productos/:id/vender', verificarJWT, async (req, res) => {
    try {
        const idLimpio = req.params.id.trim();
        const cantidadAVender = parseInt(req.body.cantidad);

        if (isNaN(cantidadAVender) || cantidadAVender <= 0) {
            return res.status(400).json({ error: "Cantidad de venta no válida" });
        }

        const producto = await Product.findById(idLimpio);
        if (!producto) return res.status(404).json({ error: "Producto no encontrado" });

        if (producto.stock < cantidadAVender) {
            return res.status(400).json({ error: "No hay suficiente stock disponible" });
        }

        producto.stock -= cantidadAVender;
        await producto.save();

        res.status(200).json({ mensaje: "Venta realizada con éxito", producto });
    } catch (error) {
        res.status(500).json({ error: "Error al procesar la venta", detalle: error.message });
    }
});

app.delete('/productos/:id', verificarJWT, async (req, res) => {
    try {
        const idLimpio = req.params.id.trim();
        const eliminado = await Product.findByIdAndDelete(idLimpio);
        if (!eliminado) return res.status(404).json({ error: "Producto no encontrado" });
        res.status(200).json({ mensaje: "Producto eliminado correctamente" });
    } catch (error) {
        res.status(400).json({ error: "Error al eliminar", detalle: error.message });
    }
});

// ==========================================
// 4. CONEXIÓN A MONGODB (ahora vía .env)
// ==========================================
const MONGO_URI = process.env.MONGO_URI || "mongodb://localhost:27017/examen";
mongoose.connect(MONGO_URI)
    .then(() => console.log(">>> [Mongoose] Conexión establecida con éxito a MongoDB <<<"))
    .catch(err => console.error(">>> [Mongoose] Error crítico de conexión:", err));

// ==========================================
// 5. INICIALIZACIÓN DEL ESCUCHA HTTP
// ==========================================
const PORT = 3000;
app.listen(PORT, () => {
    console.log(`=================================================`);
    console.log(`Servidor API REST activo en: http://localhost:${PORT}`);
    console.log(`=================================================`);
});