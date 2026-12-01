// Ejecutar desde la carpeta backend: node scripts/insertar_productos_prueba.js
// Inserta únicamente productos de prueba nuevos; no altera productos existentes.
require('dotenv').config();
const dns = require('node:dns');
dns.setServers(['1.1.1.1', '8.8.8.8']);
const mongoose = require('mongoose');
const Product = require('../models/Product');

const filas = [
  ['Arroz blanco 1 kg', 'Verde Valle', 22, 33, 25, 'pza', 1, false],
  ['Frijol negro 1 kg', 'La Sierra', 28, 41, 20, 'pza', 1, false],
  ['Azúcar estándar 1 kg', 'Zulka', 21, 30, 30, 'pza', 1, false],
  ['Sal refinada 1 kg', 'La Fina', 12, 19, 35, 'pza', 1, false],
  ['Aceite vegetal 900 ml', 'Nutrioli', 32, 46, 18, 'pza', 1, false],
  ['Leche entera 1 L', 'Lala', 21, 28, 24, 'pza', 1, false],
  ['Café soluble 100 g', 'Nescafé', 58, 78, 12, 'pza', 1, false],
  ['Galletas Marías 170 g', 'Gamesa', 15, 22, 30, 'pza', 1, false],
  ['Pasta espagueti 200 g', 'La Moderna', 9, 15, 42, 'pza', 1, false],
  ['Atún en agua 140 g', 'Dolores', 17, 25, 18, 'pza', 1, false],
  ['Sardinas en tomate 425 g', 'Ponto', 29, 40, 12, 'pza', 1, false],
  ['Mayonesa 390 g', 'McCormick', 30, 43, 14, 'pza', 1, false],
  ['Salsa de tomate 210 g', 'Del Fuerte', 10, 16, 28, 'pza', 1, false],
  ['Refresco cola 600 ml', 'Coca-Cola', 15, 21, 45, 'pza', 1, false],
  ['Agua natural 1 L', 'Bonafont', 9, 15, 50, 'pza', 1, false],
  ['Papas fritas 42 g', 'Sabritas', 13, 19, 36, 'pza', 1, false],
  ['Jabón de lavandería 400 g', 'Zote', 16, 24, 22, 'pza', 1, false],
  ['Detergente en polvo 1 kg', 'Roma', 28, 39, 19, 'pza', 1, false],
  ['Papel higiénico 4 rollos', 'Regio', 29, 42, 21, 'pza', 1, false],
  ['Huevo blanco por pieza', 'Genérico', 2.5, 4, 80, 'pza', 1, false],
];

async function main() {
  if (!process.env.MONGO_URI) throw new Error('Falta MONGO_URI en backend/.env');
  await mongoose.connect(process.env.MONGO_URI, { serverSelectionTimeoutMS: 15000 });
  if (mongoose.connection.name !== 'punto_de_venta') {
    throw new Error(`Base inesperada: ${mongoose.connection.name}. Se esperaba punto_de_venta`);
  }
  const operaciones = filas.map(([name, brand, purchase_price, sale_price, stock, unit, category_id, is_fractional], i) => ({
    updateOne: {
      filter: { bar_code: String(7509900000001 + i) },
      update: { $setOnInsert: {
        name, brand, purchase_price, sale_price, stock, min_stock: 5,
        unit, category_id, is_fractional,
        bar_code: String(7509900000001 + i),
        description: 'Producto de prueba SOA; precios y marcas ilustrativos, no catálogo comercial.',
      } },
      upsert: true,
    },
  }));
  const resultado = await Product.bulkWrite(operaciones, { ordered: false });
  console.log(`Base: ${mongoose.connection.name}`);
  console.log(`Productos nuevos: ${resultado.upsertedCount}`);
  console.log(`Productos ya existentes (sin cambios): ${resultado.matchedCount}`);
  console.log(`Total en la colección products: ${await Product.countDocuments()}`);
  console.log('Para probar una venta: Refresco cola 600 ml, código 7509900000014, stock inicial 45.');
}
main().catch(e => { console.error('Error al insertar:', e.message); process.exitCode = 1; })
  .finally(() => mongoose.disconnect());
