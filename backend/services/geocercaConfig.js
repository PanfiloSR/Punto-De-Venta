'use strict';
const ID = 'geocerca';
const RADIO = 100;
function coordenadasValidas(lat, lon) {
  return Number.isFinite(lat) && Number.isFinite(lon) && Math.abs(lat)<=90 && Math.abs(lon)<=180;
}
function evidenciaValida(p, ahora = Date.now()) {
  return !!p && coordenadasValidas(p.latitude,p.longitude) &&
    Number.isFinite(p.accuracy) && p.accuracy>0 && p.accuracy<=50 &&
    p.mocked===false && typeof p.timestamp==='string' &&
    Number.isFinite(Date.parse(p.timestamp)) && Math.abs(ahora-Date.parse(p.timestamp))<=120000;
}
function crearServicio(Model, env = process.env) {
  return {
    async obtener() {
      const doc = await Model.findById(ID).lean();
      if (doc?.habilitada === false) return {habilitada:false,latitude:doc.latitude,longitude:doc.longitude,radio:RADIO};
      if (doc && coordenadasValidas(doc.latitude,doc.longitude)) {
        return {habilitada:true,latitude:doc.latitude,longitude:doc.longitude,radio:RADIO,actualizadoEn:doc.updatedAt};
      }
      const lat=Number(env.STORE_LATITUDE), lon=Number(env.STORE_LONGITUDE);
      if (!env.STORE_LATITUDE?.trim() || !env.STORE_LONGITUDE?.trim() || !coordenadasValidas(lat,lon)) return null;
      return {habilitada:true,latitude:lat,longitude:lon,radio:RADIO};
    },
    async estado() {
      const doc = await Model.findById(ID).lean();
      return {habilitada: doc?.habilitada !== false};
    },
    async cambiarEstado(habilitada, uid) {
      if (typeof habilitada !== 'boolean' || !uid) throw new Error('Estado inválido');
      if (habilitada) {
        const doc = await Model.findById(ID).lean();
        const lat = Number(env.STORE_LATITUDE), lon = Number(env.STORE_LONGITUDE);
        if (!coordenadasValidas(doc?.latitude,doc?.longitude) &&
            !(env.STORE_LATITUDE?.trim() && env.STORE_LONGITUDE?.trim() && coordenadasValidas(lat,lon))) {
          return null;
        }
      }
      await Model.findOneAndUpdate({_id:ID}, {$set:{habilitada,actualizadoPor:uid}}, {upsert:true,new:true,runValidators:true});
      return {habilitada};
    },
    async guardar(p, uid) {
      if (!evidenciaValida(p) || !uid) throw new Error('Ubicación inválida');
      // Un único documento compartido: no se almacena historial de movimientos.
      const doc = await Model.findOneAndUpdate({_id:ID}, {$set:{latitude:p.latitude,longitude:p.longitude,accuracy:p.accuracy,actualizadoPor:uid}}, {upsert:true,new:true,runValidators:true});
      return {habilitada:doc.habilitada !== false,latitude:doc.latitude,longitude:doc.longitude,radio:RADIO,actualizadoEn:doc.updatedAt};
    },
  };
}
function servicio() { return crearServicio(require('../models/UbicacionTienda')); }
function crearHandlers(svc) {
  return {
    async obtener(req,res,next) {
      try {
        const config=await svc.obtener();
        return config ? res.json(config) : res.status(404).json({error:'El administrador debe configurar la ubicación de ventas.'});
      } catch(e) { return next(e); }
    },
    async estado(req,res,next) {
      try { return res.json(await svc.estado()); } catch(e) { return next(e); }
    },
    async cambiarEstado(req,res,next) {
      const rol=String(req.user?.perfil?.role_id?.name || '').trim().toLowerCase();
      if (!['administrador','superadministrador'].includes(rol)) return res.status(403).json({error:'Solo un administrador puede cambiar la geocerca.'});
      if (typeof req.body?.habilitada !== 'boolean') return res.status(400).json({error:'Estado inválido.'});
      try {
        const config = await svc.cambiarEstado(req.body.habilitada,req.user.uid);
        return config ? res.json(config) : res.status(409).json({error:'Primero guarda la ubicación de ventas desde Android.'});
      } catch(e) { return next(e); }
    },
    async guardar(req,res,next) {
      // Defensa adicional a permitirRoles: jamás usar un rol enviado en el body.
      const rol=String(req.user?.perfil?.role_id?.name || '').trim().toLowerCase();
      if (!['administrador','superadministrador'].includes(rol)) return res.status(403).json({error:'Solo un administrador puede cambiar la ubicación de ventas.'});
      if (!evidenciaValida(req.body)) return res.status(400).json({error:'Ubicación antigua, simulada o imprecisa (máximo 50 m). Intenta de nuevo.'});
      try { return res.json(await svc.guardar(req.body,req.user.uid)); }
      catch(e) { return next(e); }
    }
  };
}
module.exports={crearServicio,servicio,crearHandlers,evidenciaValida};
