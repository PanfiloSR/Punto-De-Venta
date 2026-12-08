"""Contratos de datos del agente (equivalente a evento.go)."""
import ipaddress
from datetime import datetime, timezone
from enum import Enum
from typing import Any

from pydantic import BaseModel, ConfigDict, Field, field_validator


class TipoEvento(str, Enum):
    LOGIN_OK = "login_ok"
    LOGIN_FAIL = "login_fail"
    TOKEN_INVALIDO = "token_invalido"
    DB_QUERY = "db_query"


class Severidad(str, Enum):
    BAJA = "baja"
    MEDIA = "media"
    ALTA = "alta"
    CRITICA = "critica"


class Evento(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True)

    tipo: TipoEvento
    usuario: str | None = Field(default=None, max_length=120)
    rol: str | None = Field(default=None, max_length=40)
    ip: str | None = Field(default=None, max_length=45)
    pais: str | None = Field(default=None, max_length=2)  # ISO-3166 alfa-2
    user_agent: str | None = Field(default=None, max_length=255)
    detalle: str | None = Field(default=None, max_length=2000)
    fecha: datetime = Field(default_factory=lambda: datetime.now(timezone.utc))

    @field_validator("usuario", "rol", "ip", "pais", "user_agent", "detalle", mode="before")
    @classmethod
    def _vacio_a_none(cls, valor):
        if isinstance(valor, str) and not valor.strip():
            return None
        return valor

    @field_validator("ip")
    @classmethod
    def _normalizar_ip(cls, valor: str | None) -> str | None:
        if valor is None:
            return None
        try:
            ip = ipaddress.ip_address(valor)
        except ValueError:
            return None  # una IP malformada no debe tumbar el evento
        if ip.version == 6 and ip.ipv4_mapped:
            ip = ip.ipv4_mapped  # ::ffff:1.2.3.4 -> 1.2.3.4
        return str(ip)

    @field_validator("pais")
    @classmethod
    def _pais_mayusculas(cls, valor: str | None) -> str | None:
        return valor.upper() if valor else None

    @field_validator("fecha")
    @classmethod
    def _fecha_utc(cls, valor: datetime) -> datetime:
        if valor.tzinfo is None:
            return valor.replace(tzinfo=timezone.utc)
        return valor.astimezone(timezone.utc)


class Alerta(BaseModel):
    regla: str
    severidad: Severidad
    mensaje: str
    usuario: str | None = None
    ip: str | None = None
    fecha: datetime
    # Datos técnicos SIN datos personales: es lo único que se envía a Groq.
    contexto: dict[str, Any] = Field(default_factory=dict)
    analisis: str | None = None
    id: int | None = None
