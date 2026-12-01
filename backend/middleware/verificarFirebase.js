// Registro inicial: valida la identidad Firebase sin exigir perfil previo en MongoDB.
const auth = require('../config/firebaseAdmin');
module.exports = async function verificarFirebase(req, res, next) {
  const header = req.headers.authorization || '';
  if (!header.startsWith('Bearer ')) {
    return res.status(401).json({error:'Falta el token de Firebase.'});
  }
  try {
    const token = header.slice(7).trim();
    const decoded = await auth.verifyIdToken(token, true);
    if (!decoded.uid || !decoded.email) { // email_verified no es obligatorio para pruebas
      return res.status(401).json({error:'El token no contiene una identidad válida.'});
    }
    req.user = {uid:decoded.uid, email:decoded.email};
    return next();
  } catch (error) {
    console.error('[Cliente/registro] Token Firebase rechazado:', error.code || error.message);
    return res.status(401).json({error:'Token Firebase inválido o expirado.'});
  }
};
