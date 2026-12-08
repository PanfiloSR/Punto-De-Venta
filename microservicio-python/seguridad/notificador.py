"""Envío de alertas por Telegram (equivalente a telegram.go, con reintentos)."""
import logging
import time
from zoneinfo import ZoneInfo

import httpx

from .config import Config
from .modelos import Alerta, Severidad

# httpx registra la URL completa en INFO y la de Telegram lleva el token del bot.
logging.getLogger("httpx").setLevel(logging.WARNING)
log = logging.getLogger("punto_de_venta.seguridad.notificador")

_ICONOS = {Severidad.BAJA: "ℹ️", Severidad.MEDIA: "⚠️", Severidad.ALTA: "🚨", Severidad.CRITICA: "🔥"}
_MAX_TELEGRAM = 4000  # el límite real es 4096 caracteres


class Notificador:
    def __init__(self, config: Config):
        self._cfg = config
        self._tz = ZoneInfo(config.zona_horaria)

    @property
    def configurado(self) -> bool:
        return bool(self._cfg.telegram_token and self._cfg.telegram_chat_id)

    def formatear(self, alerta: Alerta) -> str:
        hora = alerta.fecha.astimezone(self._tz).strftime("%Y-%m-%d %H:%M:%S")
        lineas = [
            f"{_ICONOS[alerta.severidad]} ALERTA [{alerta.severidad.value.upper()}]: {alerta.regla}",
            alerta.mensaje,
            f"IP: {alerta.ip or 'desconocida'}",
            f"Hora: {hora}",
        ]
        if alerta.analisis:
            lineas += ["", "🤖 Análisis:", alerta.analisis]
        return "\n".join(lineas)

    def enviar(self, texto: str) -> bool:
        if not self.configurado:
            log.warning("Telegram sin configurar (TELEGRAM_TOKEN / TELEGRAM_CHAT_ID)")
            return False
        url = f"https://api.telegram.org/bot{self._cfg.telegram_token}/sendMessage"
        cuerpo = {"chat_id": self._cfg.telegram_chat_id, "text": texto[:_MAX_TELEGRAM],
                  "disable_web_page_preview": True}
        for intento in range(1, 4):
            try:
                resp = httpx.post(url, json=cuerpo, timeout=10.0)
                if resp.status_code == 200:
                    return True
                if resp.status_code == 429:
                    time.sleep(min(self._retry_after(resp), 10))
                    continue
                if 400 <= resp.status_code < 500:
                    log.error("Telegram rechazó el mensaje (HTTP %s)", resp.status_code)
                    return False
                log.warning("Telegram respondió HTTP %s (intento %d)", resp.status_code, intento)
            except httpx.HTTPError as exc:
                # No se registra `exc` completo: algunas excepciones incluyen la URL con el token.
                log.warning("Telegram no respondió (%s), intento %d", type(exc).__name__, intento)
            time.sleep(intento)
        log.error("No se pudo enviar el mensaje a Telegram tras 3 intentos")
        return False

    @staticmethod
    def _retry_after(resp: httpx.Response) -> int:
        try:
            return int(resp.json().get("parameters", {}).get("retry_after", 2))
        except Exception:
            return 2
