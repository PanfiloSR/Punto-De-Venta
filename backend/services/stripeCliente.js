'use strict';
// Crea (una sola vez) el cliente de Stripe a partir de STRIPE_SECRET_KEY.
// Regla de seguridad: en este proyecto SOLO se aceptan claves de prueba (sk_test_).
const Stripe = require('stripe');

let cliente = null;

function obtenerStripe() {
  if (cliente) return cliente;
  const clave = process.env.STRIPE_SECRET_KEY || '';
  if (!clave) {
    throw Object.assign(new Error('Stripe no está configurado en el servidor.'), { status: 503 });
  }
  if (!clave.startsWith('sk_test_')) {
    throw Object.assign(new Error('Solo se permiten claves de prueba de Stripe (sk_test_).'), { status: 500 });
  }
  cliente = new Stripe(clave);
  return cliente;
}

module.exports = { obtenerStripe };
