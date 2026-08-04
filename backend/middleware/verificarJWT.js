const auth = require('../config/firebaseAdmin');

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
    console.log("❌ [Seguridad] Error detallado de Firebase Admin:");
    console.log("👉 Código de Error:", error.code);
    console.log("👉 Mensaje:", error.message);

    return res.status(401).json({
      error: "Token inválido o expirado",
      detalle: error.message
    });
  }
};

module.exports = verificarJWT;