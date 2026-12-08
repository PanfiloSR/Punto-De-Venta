"""Persistencia en PostgreSQL (esquema `auditoria`, ver sql/seguridad_01_auditoria.sql)."""
from typing import Callable

from psycopg.rows import dict_row
from psycopg.types.json import Jsonb

from .modelos import Alerta, Evento, Severidad


class Almacen:
    def __init__(self, conectar: Callable):
        self._conectar = conectar  # la misma función conectar() de main.py

    def guardar_evento(self, ev: Evento) -> None:
        with self._conectar() as conn, conn.cursor() as cur:
            cur.execute(
                """INSERT INTO auditoria.eventos
                   (tipo, usuario, rol, ip, pais, user_agent, detalle, fecha)
                   VALUES (%s, %s, %s, %s, %s, %s, %s, %s)""",
                (ev.tipo.value, ev.usuario, ev.rol, ev.ip, ev.pais,
                 ev.user_agent, ev.detalle, ev.fecha),
            )

    def guardar_alerta(self, a: Alerta) -> int:
        with self._conectar() as conn, conn.cursor() as cur:
            cur.execute(
                """INSERT INTO auditoria.alertas
                   (regla, severidad, mensaje, analisis, usuario, ip, contexto, fecha)
                   VALUES (%s, %s, %s, %s, %s, %s, %s, %s) RETURNING id""",
                (a.regla, a.severidad.value, a.mensaje, a.analisis, a.usuario,
                 a.ip, Jsonb(a.contexto), a.fecha),
            )
            return cur.fetchone()[0]

    def marcar_notificada(self, alerta_id: int) -> None:
        with self._conectar() as conn, conn.cursor() as cur:
            cur.execute("UPDATE auditoria.alertas SET notificada = true WHERE id = %s", (alerta_id,))

    def listar_alertas(self, limite: int = 50, severidad: Severidad | None = None) -> list[dict]:
        sql = """SELECT id, regla, severidad, mensaje, analisis, usuario, ip,
                        contexto, notificada, fecha
                 FROM auditoria.alertas"""
        params: list = []
        if severidad is not None:
            sql += " WHERE severidad = %s"
            params.append(severidad.value)
        sql += " ORDER BY fecha DESC LIMIT %s"
        params.append(limite)
        with self._conectar() as conn, conn.cursor(row_factory=dict_row) as cur:
            cur.execute(sql, params)
            return cur.fetchall()
