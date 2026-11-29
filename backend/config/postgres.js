// Conexion PostgreSQL: local o cloud. Conserva PGHOST/PGPORT/PGDATABASE/PGUSER/PGPASSWORD.
// PGSSL=true habilita TLS con validacion de certificado en servicios administrados.
require('dotenv').config();
const { Pool } = require('pg');

const pool = new Pool({
  host: process.env.PGHOST || 'localhost',
  port: Number(process.env.PGPORT || 5432),
  database: process.env.PGDATABASE || 'punto_de_venta',
  user: process.env.PGUSER || 'postgres',
  password: process.env.PGPASSWORD,
  max: Number(process.env.PGPOOL_MAX || 10),
  connectionTimeoutMillis: 10000,
  idleTimeoutMillis: 30000,
  ssl: process.env.PGSSL === 'true' ? { rejectUnauthorized: true } : false,
});
pool.on('error', error => console.error('[PostgreSQL] Error en conexion inactiva:', error.message));
module.exports = pool;
