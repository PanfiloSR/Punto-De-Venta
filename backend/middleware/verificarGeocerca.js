'use strict';
const RADIO = 100;
const MAX_PRECISION = 50;
const rad = x => x * Math.PI / 180;
function distancia(lat1, lon1, lat2, lon2) {
  const a = Math.sin(rad(lat2-lat1)/2)**2 + Math.cos(rad(lat1))*Math.cos(rad(lat2))*Math.sin(rad(lon2-lon1)/2)**2;
  return 6371000 * 2 * Math.asin(Math.sqrt(Math.min(1, Math.max(0,a))));
}
function validarGeocerca(ubicacion, env = process.env, ahora = Date.now()) {
  if (ubicacion === undefined && env.GEOCERCA_OBLIGATORIA !== 'true') return null;
  if (!ubicacion || typeof ubicacion !== 'object') return {status:403,error:'Se requiere ubicación para realizar el cobro.'};
  const lat=Number(env.STORE_LATITUDE), lon=Number(env.STORE_LONGITUDE);
  if (!env.STORE_LATITUDE?.trim() || !env.STORE_LONGITUDE?.trim() || !Number.isFinite(lat) || !Number.isFinite(lon) || Math.abs(lat)>90 || Math.abs(lon)>180) return {status:503,error:'Geocerca no configurada en el servidor.'};
  const {latitude,longitude,accuracy,timestamp,mocked}=ubicacion;
  if (![latitude,longitude,accuracy].every(Number.isFinite) || Math.abs(latitude)>90 || Math.abs(longitude)>180 || accuracy<=0 || accuracy>MAX_PRECISION || mocked!==false || typeof timestamp!=='string' || !Number.isFinite(Date.parse(timestamp)) || Math.abs(ahora-Date.parse(timestamp))>120000) return {status:403,error:'Ubicación inválida, simulada, antigua o imprecisa.'};
  if (distancia(lat,lon,latitude,longitude)>RADIO) return {status:403,error:'Fuera del radio permitido de 100 metros.'};
  return null;
}
function crearMiddleware(svc) {
  return async (req,res,next) => {
    if (req.body?.ubicacion === undefined && process.env.GEOCERCA_OBLIGATORIA !== 'true') return next();
    try {
      const config=await svc.obtener();
      if (config?.habilitada === false) return next();
      const env={...process.env, STORE_LATITUDE:config ? String(config.latitude) : '', STORE_LONGITUDE:config ? String(config.longitude) : ''};
      const error=validarGeocerca(req.body?.ubicacion,env);
      if(error) return res.status(error.status).json({error:error.error});
      return next();
    } catch(e) { return res.status(503).json({error:'No se pudo consultar la configuración de ubicación. Intenta nuevamente.'}); }
  };
}
function verificarGeocerca(req,res,next) {
  return crearMiddleware(require('../services/geocercaConfig').servicio())(req,res,next);
}
module.exports={verificarGeocerca,validarGeocerca,distancia,crearMiddleware};
