from datetime import datetime, timedelta, timezone

from fastapi import FastAPI, Header, HTTPException
from fastapi.testclient import TestClient

from seguridad.config import Config
from seguridad.modelos import Evento, TipoEvento
from seguridad.router import crear_router
from seguridad.servicio import AgenteSeguridad

T0 = datetime(2026, 12, 7, 18, 0, 0, tzinfo=timezone.utc)


class AlmacenFalso:
    def __init__(self, falla=False):
        self.eventos, self.alertas, self.notificadas, self.falla = [], [], [], falla

    def guardar_evento(self, ev):
        if self.falla:
            raise RuntimeError("BD caída")
        self.eventos.append(ev)

    def guardar_alerta(self, a):
        if self.falla:
            raise RuntimeError("BD caída")
        self.alertas.append(a)
        return len(self.alertas)

    def marcar_notificada(self, i):
        self.notificadas.append(i)

    def listar_alertas(self, limite, severidad):
        return []


class NotificadorFalso:
    configurado = True

    def __init__(self):
        self.enviados = []

    def formatear(self, a):
        return f"{a.regla}|{a.analisis}"

    def enviar(self, texto):
        self.enviados.append(texto)
        return True


class AnalistaFalso:
    activo = True

    def analizar(self, a):
        return "analisis-fake"


def agente(falla_bd=False):
    ag = AgenteSeguridad(conectar=None, config=Config(umbral_fuerza_bruta=1))
    ag.almacen, ag.notificador, ag.analista = AlmacenFalso(falla_bd), NotificadorFalso(), AnalistaFalso()
    return ag


def dos_fallos(ag):
    for i in range(2):
        r = ag.procesar(Evento(tipo=TipoEvento.LOGIN_FAIL, ip="8.8.8.8", fecha=T0 + timedelta(seconds=i)))
    return r


def test_flujo_completo():
    ag = agente()
    alertas = dos_fallos(ag)
    assert len(alertas) == 1 and len(ag.almacen.eventos) == 2
    assert ag.notificador.enviados == ["Fuerza bruta|analisis-fake"]
    assert ag.almacen.notificadas == [1]


def test_si_la_bd_falla_la_alerta_llega_igual_a_telegram():
    ag = agente(falla_bd=True)
    dos_fallos(ag)
    assert ag.notificador.enviados == ["Fuerza bruta|analisis-fake"]


def test_router_requiere_clave_y_acepta_eventos():
    ag = agente()

    def verificar(x_internal_api_key: str | None = Header(default=None)):
        if x_internal_api_key != "k":
            raise HTTPException(401, "no")

    app = FastAPI()
    app.include_router(crear_router(ag, verificar))
    c = TestClient(app)
    cuerpo = {"tipo": "login_fail", "ip": "8.8.8.8"}
    assert c.post("/seguridad/eventos", json=cuerpo).status_code == 401
    r = c.post("/seguridad/eventos", json=cuerpo, headers={"X-Internal-Api-Key": "k"})
    assert r.status_code == 202 and len(ag.almacen.eventos) == 1  # BackgroundTasks corre en TestClient
    assert c.post("/seguridad/eventos", json={"tipo": "otro"}, headers={"X-Internal-Api-Key": "k"}).status_code == 422
    assert c.get("/seguridad/estado", headers={"X-Internal-Api-Key": "k"}).json()["telegram_configurado"] is True
