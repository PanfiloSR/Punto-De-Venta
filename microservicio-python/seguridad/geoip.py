"""Resolución IP -> país con una base GeoLite2 local (sin enviar IPs a terceros)."""
import ipaddress
import logging

log = logging.getLogger("punto_de_venta.seguridad.geoip")


class GeoIP:
    def __init__(self, ruta_db: str):
        self._lector = None
        if not ruta_db:
            log.info("GEOIP_DB_PATH no configurado: la regla de viaje imposible depende del país del emisor")
            return
        try:
            import geoip2.database  # import perezoso: es una dependencia opcional

            self._lector = geoip2.database.Reader(ruta_db)
            log.info("GeoIP cargado desde %s", ruta_db)
        except Exception as exc:
            log.warning("No se pudo cargar GeoIP (%s): %s", ruta_db, type(exc).__name__)

    @property
    def disponible(self) -> bool:
        return self._lector is not None

    def pais(self, ip: str | None) -> str | None:
        if not self._lector or not ip:
            return None
        try:
            if not ipaddress.ip_address(ip).is_global:
                return None  # IPs privadas/locales no tienen país
            return self._lector.country(ip).country.iso_code
        except Exception:  # IP no encontrada, base corrupta, etc.
            return None

    def cerrar(self) -> None:
        if self._lector:
            self._lector.close()
