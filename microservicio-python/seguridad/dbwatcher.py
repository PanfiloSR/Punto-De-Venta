"""Vigilante de BD (opcional). Equivalente a dbwatcher.go pero para PostgreSQL.

LIMITACIÓN: PostgreSQL no tiene un general_log consultable como MySQL. Este vigilante
muestrea `pg_stat_activity` cada pocos segundos, así que NO ve consultas más rápidas que el
intervalo. Para auditoría completa habilita la extensión pgaudit en Supabase.

Requiere que el usuario de conexión pueda ver las sesiones de otros (rol pg_monitor).
Para no inundar la tabla de eventos solo reporta lo relevante: comandos privilegiados y,
si SEGURIDAD_DB_IPS_PERMITIDAS está definida, conexiones desde IPs fuera de esa lista.
"""
import asyncio
import logging
import time
from typing import Callable

from .config import Config
from .modelos import Evento, TipoEvento
from .motor import COMANDOS_PRIVILEGIADOS
from .servicio import AgenteSeguridad

log = logging.getLogger("punto_de_venta.seguridad.dbwatcher")

_SQL = """
SELECT usename, host(client_addr), query_start, query
FROM pg_stat_activity
WHERE datname = current_database()
  AND pid <> pg_backend_pid()
  AND state = 'active'
  AND usename IS NOT NULL
  AND query_start IS NOT NULL
"""


def _relevante(ip: str | None, query: str, cfg: Config) -> bool:
    partes = query.split(None, 1)
    if partes and partes[0].upper() in COMANDOS_PRIVILEGIADOS:
        return True
    return bool(cfg.ips_bd_permitidas and ip and ip not in cfg.ips_bd_permitidas)


def _sondear(conectar: Callable, estado: dict) -> list[tuple]:
    """Corre en un hilo. Mantiene una conexión persistente para no abrir TLS cada pocos segundos."""
    try:
        if estado.get("conn") is None or estado["conn"].closed:
            estado["conn"] = conectar()
            estado["conn"].autocommit = True
        with estado["conn"].cursor() as cur:
            cur.execute(_SQL)
            return cur.fetchall()
    except Exception:
        conn, estado["conn"] = estado.get("conn"), None
        if conn is not None:
            try:
                conn.close()
            except Exception:
                pass
        raise


async def vigilar_bd(agente: AgenteSeguridad, conectar: Callable) -> None:
    cfg = agente.config
    estado: dict = {"conn": None}
    vistos: dict[tuple, float] = {}  # (usuario, inicio, query) -> instante en que se vio
    log.info("Vigilante de BD iniciado (cada %s s)", cfg.dbwatcher_intervalo_seg)
    try:
        while True:
            try:
                filas = await asyncio.to_thread(_sondear, conectar, estado)
                ahora = time.monotonic()
                for usuario, ip, inicio, query in filas:
                    clave = (usuario, inicio, query)
                    if clave in vistos or not _relevante(ip, query, cfg):
                        continue
                    vistos[clave] = ahora
                    ev = Evento(tipo=TipoEvento.DB_QUERY, usuario=usuario, ip=ip,
                                detalle=query[:2000], fecha=inicio)
                    await asyncio.to_thread(agente.procesar, ev)
                for clave in [k for k, t in vistos.items() if ahora - t > 600]:
                    del vistos[clave]
            except asyncio.CancelledError:
                raise
            except Exception as exc:
                log.warning("Vigilante de BD: error (%s); reintentando", type(exc).__name__)
            await asyncio.sleep(cfg.dbwatcher_intervalo_seg)
    finally:
        if estado.get("conn") is not None:
            estado["conn"].close()
