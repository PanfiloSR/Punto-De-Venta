"""Orquestador: el mismo flujo lo usan el router HTTP y el vigilante de BD."""
import logging
from typing import Callable

from .almacen import Almacen
from .analista import Analista
from .config import Config
from .geoip import GeoIP
from .modelos import Alerta, Evento
from .motor import Motor
from .notificador import Notificador

log = logging.getLogger("punto_de_venta.seguridad")


class AgenteSeguridad:
    def __init__(self, conectar: Callable, config: Config | None = None):
        self.config = config or Config.desde_entorno()
        self.motor = Motor(self.config)
        self.almacen = Almacen(conectar)
        self.geoip = GeoIP(self.config.geoip_db)
        self.analista = Analista(self.config)
        self.notificador = Notificador(self.config)

    def procesar(self, ev: Evento) -> list[Alerta]:
        """Enriquecer -> guardar -> evaluar -> (analizar, guardar, notificar) por alerta.

        Cada paso aislado: que falle la BD o Groq no impide que llegue la alerta a Telegram.
        """
        if not self.config.habilitado:
            return []
        if not ev.pais:
            ev.pais = self.geoip.pais(ev.ip)
        try:
            self.almacen.guardar_evento(ev)
        except Exception:
            log.exception("No se pudo guardar el evento %s", ev.tipo.value)

        try:
            alertas = self.motor.evaluar(ev)
        except Exception:
            log.exception("Falló la evaluación de reglas")
            return []

        for alerta in alertas:
            try:
                self._gestionar(alerta)
            except Exception:
                log.exception("Falló la gestión de la alerta '%s'", alerta.regla)
        return alertas

    def _gestionar(self, alerta: Alerta) -> None:
        log.warning("ALERTA [%s] %s: %s", alerta.severidad.value, alerta.regla, alerta.mensaje)
        alerta.analisis = self.analista.analizar(alerta)
        try:
            alerta.id = self.almacen.guardar_alerta(alerta)
        except Exception:
            log.exception("No se pudo guardar la alerta '%s'", alerta.regla)
        enviada = self.notificador.enviar(self.notificador.formatear(alerta))
        if enviada and alerta.id is not None:
            try:
                self.almacen.marcar_notificada(alerta.id)
            except Exception:
                log.exception("No se pudo marcar la alerta %s como notificada", alerta.id)

    def cerrar(self) -> None:
        self.geoip.cerrar()
