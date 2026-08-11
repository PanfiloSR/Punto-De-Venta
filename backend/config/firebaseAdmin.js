const { initializeApp, cert } = require('firebase-admin/app');
const { getAuth } = require('firebase-admin/auth');

// En producción (Render), las credenciales vienen de una variable de
// entorno con el JSON completo como texto. En desarrollo local, se sigue
// leyendo el archivo serviceAccountKey.json como siempre.
let serviceAccount;

if (process.env.FIREBASE_SERVICE_ACCOUNT) {
  serviceAccount = JSON.parse(process.env.FIREBASE_SERVICE_ACCOUNT);
} else {
  serviceAccount = require('../serviceAccountKey.json');
}

initializeApp({
  credential: cert(serviceAccount),
});

const auth = getAuth();

module.exports = auth;