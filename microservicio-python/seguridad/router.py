"""Endpoints HTTP del agente. Protegidos con X-Internal-Api-Key (solo Node los llama)."""
import logging

from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException, Query
from fastapi.encoders import jsonable_encoder

from .modelos import Evento, Severidad
from .servicio import AgenteSeguridad

log = logging.getLogger("punto_de_venta.seguridad.router")


def crear_router(agente: AgenteSeguridad, verificar_servicio) -> APIRouter:
    router = APIRouter(
        prefix="/seguridad",
        tags=["Seguridad"],
        dependencies=[Depends(verificar_servicio)],
    )

    @router.post("/eventos", status_code=202)
    def recibir_evento(evento: Evento, tareas: BackgroundTasks):
        """Node reporta un evento; se procesa en segundo plano para no frenar el login."""
        if not agente.config.habilitado:
            return {"aceptado": False, "motivo": "modulo deshabilitado"}
        tareas.add_task(agente.procesar, evento)
        return {"aceptado": True}

    @router.get("/alertas")
    def listar_alertas(
        limite: int = Query(default=50, ge=1, le=200),
        severidad: Severidad | None = None,
    ):
        try:
            alertas = agente.almacen.listar_alertas(limite, severidad)
            return jsonable_encoder({"total": len(alertas), "alertas": alertas})
        except Exception:
            log.exception("Falló la consulta de alertas")
            raise HTTPException(503, "No se pudieron consultar las alertas")

    @router.get("/estado")
    def estado():
        cfg = agente.config
        return {
            "habilitado": cfg.habilitado,
            "analisis_ia": agente.analista.activo,
            "modelo": cfg.groq_modelo,
            "telegram_configurado": agente.notificador.configurado,
            "geoip_disponible": agente.geoip.disponible,
            "dbwatcher": cfg.dbwatcher_habilitado,
        }

    @router.post("/prueba-telegram")
    def prueba_telegram():
        if not agente.notificador.enviar("✅ Prueba del agente de seguridad: Telegram funciona."):
            raise HTTPException(502, "Telegram no aceptó el mensaje; revisa TELEGRAM_TOKEN y TELEGRAM_CHAT_ID")
        return {"enviado": True}

    return router
