"""Configuración del agente de seguridad.

Todo se lee del entorno (.env) al construir el agente, nunca al importar el módulo,
para que main.py pueda cargar primero el .env.
"""
import os
from dataclasses import dataclass, field


def _texto(nombre: str, defecto: str = "") -> str:
    return os.getenv(nombre, defecto).strip()


def _entero(nombre: str, defecto: int) -> int:
    try:
        return int(os.getenv(nombre, "").strip() or defecto)
    except ValueError:
        return defecto


def _booleano(nombre: str, defecto: bool) -> bool:
    valor = os.getenv(nombre, "").strip().lower()
    if not valor:
        return defecto
    return valor in {"1", "true", "yes", "si", "sí"}


def _lista(nombre: str, defecto: str = "", minusculas: bool = False) -> tuple[str, ...]:
    crudo = os.getenv(nombre, defecto)
    items = (p.strip() for p in crudo.split(","))
    return tuple((p.lower() if minusculas else p) for p in items if p)


@dataclass(frozen=True)
class Config:
    # --- General ---
    habilitado: bool = True
    zona_horaria: str = "America/Mexico_City"  # para la regla de horario inusual

    # --- Reglas ---
    umbral_fuerza_bruta: int = 5          # alerta si hay MÁS de N fallos en la ventana
    ventana_fuerza_bruta_seg: int = 60
    ventana_viaje_seg: int = 3600         # dos países distintos dentro de esta ventana
    hora_inicio: int = 6                  # horario normal: [inicio, fin) hora local
    hora_fin: int = 22
    roles_privilegiados: tuple[str, ...] = ("administrador", "superadministrador")
    cooldown_seg: int = 60                # anti-spam por clave de alerta
    ips_bd_permitidas: tuple[str, ...] = ()  # vacío = regla "conexión directa" desactivada

    # --- Groq (análisis) ---
    analisis_ia: bool = True
    groq_api_key: str = field(default="", repr=False)
    groq_modelo: str = "openai/gpt-oss-120b"
    groq_timeout_seg: int = 15

    # --- Telegram ---
    telegram_token: str = field(default="", repr=False)
    telegram_chat_id: str = ""

    # --- GeoIP ---
    geoip_db: str = ""

    # --- Vigilante de BD ---
    dbwatcher_habilitado: bool = False
    dbwatcher_intervalo_seg: int = 5

    @classmethod
    def desde_entorno(cls) -> "Config":
        return cls(
            habilitado=_booleano("SEGURIDAD_HABILITADA", True),
            zona_horaria=_texto("SEGURIDAD_ZONA_HORARIA", "America/Mexico_City"),
            umbral_fuerza_bruta=_entero("SEGURIDAD_UMBRAL_FUERZA_BRUTA", 5),
            ventana_fuerza_bruta_seg=_entero("SEGURIDAD_VENTANA_FUERZA_BRUTA_SEG", 60),
            ventana_viaje_seg=_entero("SEGURIDAD_VENTANA_VIAJE_SEG", 3600),
            hora_inicio=_entero("SEGURIDAD_HORA_INICIO", 6),
            hora_fin=_entero("SEGURIDAD_HORA_FIN", 22),
            roles_privilegiados=_lista(
                "SEGURIDAD_ROLES_PRIVILEGIADOS", "administrador,superadministrador", True
            ),
            cooldown_seg=_entero("SEGURIDAD_COOLDOWN_SEG", 60),
            ips_bd_permitidas=_lista("SEGURIDAD_DB_IPS_PERMITIDAS"),
            analisis_ia=_booleano("SEGURIDAD_ANALISIS_IA", True),
            groq_api_key=_texto("GROQ_API_KEY"),
            groq_modelo=_texto("GROQ_MODEL", "openai/gpt-oss-120b"),
            groq_timeout_seg=_entero("SEGURIDAD_GROQ_TIMEOUT", 15),
            telegram_token=_texto("TELEGRAM_TOKEN"),
            telegram_chat_id=_texto("TELEGRAM_CHAT_ID"),
            geoip_db=_texto("GEOIP_DB_PATH"),
            dbwatcher_habilitado=_booleano("SEGURIDAD_DBWATCHER_HABILITADO", False),
            dbwatcher_intervalo_seg=max(1, _entero("SEGURIDAD_DBWATCHER_INTERVALO", 5)),
        )
