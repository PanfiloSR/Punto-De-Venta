"""Motor de reglas (equivalente a reglas.go). Determinista: no depende de ningún LLM.

El estado vive en memoria. Con varias instancias o reinicios se pierde; para producción
con Cloud Run usa min-instances=1 o mueve este estado a la base de datos.
"""
import logging
import threading
from collections import deque
from datetime import datetime, timedelta
from zoneinfo import ZoneInfo

from .config import Config
from .modelos import Alerta, Evento, Severidad, TipoEvento

log = logging.getLogger("punto_de_venta.seguridad.motor")

COMANDOS_PRIVILEGIADOS = frozenset({"DROP", "ALTER", "GRANT", "REVOKE", "TRUNCATE"})
_EVENTOS_DE_FALLO = {TipoEvento.LOGIN_FAIL, TipoEvento.TOKEN_INVALIDO}
_COOLDOWN_CONEXION_DIRECTA_SEG = 300
_COOLDOWN_HORARIO_SEG = 600


class Motor:
    def __init__(self, config: Config):
        self._cfg = config
        self._tz = ZoneInfo(config.zona_horaria)
        self._lock = threading.Lock()
        self._fallos: dict[str, deque[datetime]] = {}
        self._ultimo_pais: dict[str, tuple[str, datetime]] = {}
        self._avisos: dict[str, datetime] = {}
        self._ultima_purga: datetime | None = None

    # ------------------------------------------------------------------ API
    def evaluar(self, ev: Evento) -> list[Alerta]:
        with self._lock:
            self._purgar(ev.fecha)
            if ev.tipo in _EVENTOS_DE_FALLO:
                return self._fuerza_bruta(ev)
            if ev.tipo is TipoEvento.LOGIN_OK:
                return [*self._horario_inusual(ev), *self._viaje_imposible(ev)]
            if ev.tipo is TipoEvento.DB_QUERY:
                return [*self._escalada_privilegios(ev), *self._conexion_directa(ev)]
            return []

    # ---------------------------------------------------------------- reglas
    def _fuerza_bruta(self, ev: Evento) -> list[Alerta]:
        clave = ev.ip or ev.usuario
        if not clave:
            return []
        cola = self._fallos.setdefault(clave, deque())
        cola.append(ev.fecha)
        corte = ev.fecha - timedelta(seconds=self._cfg.ventana_fuerza_bruta_seg)
        while cola and cola[0] <= corte:
            cola.popleft()
        if len(cola) <= self._cfg.umbral_fuerza_bruta:
            return []
        if self._en_cooldown(f"bf:{clave}", self._cfg.cooldown_seg, ev.fecha):
            return []
        return [self._alerta(
            ev, "Fuerza bruta", Severidad.ALTA,
            f"{len(cola)} intentos fallidos en {self._cfg.ventana_fuerza_bruta_seg} s "
            f"desde {ev.ip or 'IP desconocida'} (usuario: {ev.usuario or 'desconocido'})",
            {"intentos": len(cola), "ventana_seg": self._cfg.ventana_fuerza_bruta_seg,
             "tipo_evento": ev.tipo.value},
        )]

    def _horario_inusual(self, ev: Evento) -> list[Alerta]:
        if not ev.rol or ev.rol.lower() not in self._cfg.roles_privilegiados:
            return []
        local = ev.fecha.astimezone(self._tz)
        if self._cfg.hora_inicio <= local.hour < self._cfg.hora_fin:
            return []
        if self._en_cooldown(f"hr:{ev.usuario}", _COOLDOWN_HORARIO_SEG, ev.fecha):
            return []
        return [self._alerta(
            ev, "Horario inusual", Severidad.MEDIA,
            f"Acceso de '{ev.usuario}' ({ev.rol}) a las {local:%H:%M} hora local",
            {"hora_local": f"{local:%H:%M}", "rol": ev.rol,
             "horario_normal": f"{self._cfg.hora_inicio:02d}:00-{self._cfg.hora_fin:02d}:00"},
        )]

    def _viaje_imposible(self, ev: Evento) -> list[Alerta]:
        if not ev.usuario or not ev.pais:
            return []
        previo = self._ultimo_pais.get(ev.usuario)
        self._ultimo_pais[ev.usuario] = (ev.pais, ev.fecha)
        if previo is None:
            return []
        pais_previo, fecha_previa = previo
        delta = (ev.fecha - fecha_previa).total_seconds()
        if pais_previo == ev.pais or not 0 <= delta < self._cfg.ventana_viaje_seg:
            return []
        if self._en_cooldown(f"vi:{ev.usuario}", self._cfg.cooldown_seg, ev.fecha):
            return []
        minutos = int(delta // 60)
        return [self._alerta(
            ev, "Viaje imposible", Severidad.ALTA,
            f"'{ev.usuario}' inició sesión en {pais_previo} y {minutos} min después en {ev.pais}",
            {"pais_anterior": pais_previo, "pais_actual": ev.pais, "minutos": minutos},
        )]

    def _escalada_privilegios(self, ev: Evento) -> list[Alerta]:
        partes = (ev.detalle or "").split(None, 1)
        comando = partes[0].upper() if partes else ""
        if comando not in COMANDOS_PRIVILEGIADOS:
            return []
        return [self._alerta(
            ev, "Escalada de privilegios", Severidad.CRITICA,
            f"Usuario BD '{ev.usuario}' ejecutó: {(ev.detalle or '')[:200]}",
            {"comando": comando},
        )]

    def _conexion_directa(self, ev: Evento) -> list[Alerta]:
        permitidas = self._cfg.ips_bd_permitidas
        if not ev.ip or not permitidas or ev.ip in permitidas:
            return []
        if self._en_cooldown(f"cd:{ev.ip}", _COOLDOWN_CONEXION_DIRECTA_SEG, ev.fecha):
            return []
        return [self._alerta(
            ev, "Conexión directa", Severidad.ALTA,
            f"Conexión a la BD desde una IP no autorizada: {ev.ip} (usuario {ev.usuario})",
            {"ip_autorizada": False},
        )]

    # --------------------------------------------------------------- helpers
    @staticmethod
    def _alerta(ev: Evento, regla: str, severidad: Severidad, mensaje: str, contexto: dict) -> Alerta:
        return Alerta(regla=regla, severidad=severidad, mensaje=mensaje,
                      usuario=ev.usuario, ip=ev.ip, fecha=ev.fecha, contexto=contexto)

    def _en_cooldown(self, clave: str, segundos: int, ahora: datetime) -> bool:
        """True si ya se avisó de esta clave hace poco; si no, registra el aviso."""
        previo = self._avisos.get(clave)
        if previo is not None and (ahora - previo).total_seconds() < segundos:
            return True
        self._avisos[clave] = ahora
        return False

    def _purgar(self, ahora: datetime) -> None:
        """Evita que los diccionarios crezcan sin límite (corre como máximo 1 vez por minuto)."""
        if self._ultima_purga and (ahora - self._ultima_purga).total_seconds() < 60:
            return
        self._ultima_purga = ahora
        ventana_fb = timedelta(seconds=self._cfg.ventana_fuerza_bruta_seg)
        for clave in [k for k, c in self._fallos.items() if not c or ahora - c[-1] > ventana_fb]:
            del self._fallos[clave]
        ventana_vj = timedelta(seconds=self._cfg.ventana_viaje_seg)
        for u in [k for k, (_, t) in self._ultimo_pais.items() if ahora - t > ventana_vj]:
            del self._ultimo_pais[u]
        for k in [k for k, t in self._avisos.items() if ahora - t > timedelta(hours=1)]:
            del self._avisos[k]
