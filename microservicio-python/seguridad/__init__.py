"""Agente de seguridad: detecta actividad sospechosa, la analiza con Groq y alerta por Telegram."""
from .servicio import AgenteSeguridad


def crear_agente(conectar) -> AgenteSeguridad:
    """Fábrica usada por main.py. `conectar` es la misma función que abre PostgreSQL."""
    return AgenteSeguridad(conectar)


__all__ = ["AgenteSeguridad", "crear_agente"]
