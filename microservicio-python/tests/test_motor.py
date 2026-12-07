from datetime import datetime, timedelta, timezone

from seguridad.config import Config
from seguridad.modelos import Evento, Severidad, TipoEvento
from seguridad.motor import Motor

T0 = datetime(2026, 12, 7, 18, 0, 0, tzinfo=timezone.utc)  # 12:00 en Ciudad de México


def ev(tipo, segundos=0, **kw):
    return Evento(tipo=tipo, fecha=T0 + timedelta(seconds=segundos), **kw)


def motor(**cfg):
    return Motor(Config(**cfg))


def test_fuerza_bruta_alerta_al_superar_umbral_y_respeta_cooldown():
    m = motor()
    alertas = []
    for i in range(7):
        alertas += m.evaluar(ev(TipoEvento.LOGIN_FAIL, i, ip="8.8.8.8", usuario="ana"))
    assert [a.regla for a in alertas] == ["Fuerza bruta"]  # 6.º fallo alerta; el 7.º está en cooldown
    assert alertas[0].severidad is Severidad.ALTA
    assert alertas[0].contexto["intentos"] == 6


def test_fuerza_bruta_no_alerta_si_los_fallos_estan_espaciados():
    m = motor()
    for i in range(10):
        assert m.evaluar(ev(TipoEvento.LOGIN_FAIL, i * 30, ip="8.8.8.8")) == []


def test_token_invalido_cuenta_como_fallo():
    m = motor(umbral_fuerza_bruta=2)
    alertas = []
    for i in range(3):
        alertas += m.evaluar(ev(TipoEvento.TOKEN_INVALIDO, i, ip="1.1.1.1"))
    assert len(alertas) == 1


def test_viaje_imposible():
    m = motor()
    assert m.evaluar(ev(TipoEvento.LOGIN_OK, 0, usuario="ana", pais="MX")) == []
    alertas = m.evaluar(ev(TipoEvento.LOGIN_OK, 600, usuario="ana", pais="US"))
    assert [a.regla for a in alertas] == ["Viaje imposible"]
    assert alertas[0].contexto == {"pais_anterior": "MX", "pais_actual": "US", "minutos": 10}


def test_mismo_pais_o_fuera_de_ventana_no_alerta():
    m = motor()
    m.evaluar(ev(TipoEvento.LOGIN_OK, 0, usuario="ana", pais="MX"))
    assert m.evaluar(ev(TipoEvento.LOGIN_OK, 60, usuario="ana", pais="MX")) == []
    assert m.evaluar(ev(TipoEvento.LOGIN_OK, 7200, usuario="ana", pais="US")) == []


def test_horario_inusual_solo_para_roles_privilegiados_y_usa_hora_local():
    m = motor()
    de_noche = lambda **kw: ev(TipoEvento.LOGIN_OK, 11 * 3600 + 30 * 60, **kw)  # 05:30 UTC = 23:30 local
    assert [a.regla for a in m.evaluar(de_noche(usuario="root", rol="Administrador"))] == ["Horario inusual"]
    assert m.evaluar(de_noche(usuario="vende", rol="Vendedor")) == []
    assert m.evaluar(ev(TipoEvento.LOGIN_OK, 0, usuario="root2", rol="Administrador")) == []  # 12:00 local


def test_escalada_de_privilegios():
    m = motor()
    a = m.evaluar(ev(TipoEvento.DB_QUERY, usuario="x", detalle="  drop table ventas"))
    assert [x.regla for x in a] == ["Escalada de privilegios"] and a[0].severidad is Severidad.CRITICA
    assert m.evaluar(ev(TipoEvento.DB_QUERY, usuario="x", detalle="SELECT * FROM ventas")) == []


def test_conexion_directa_requiere_lista_y_tiene_cooldown():
    assert motor().evaluar(ev(TipoEvento.DB_QUERY, ip="9.9.9.9", detalle="SELECT 1")) == []
    m = motor(ips_bd_permitidas=("10.0.0.5",))
    assert m.evaluar(ev(TipoEvento.DB_QUERY, ip="10.0.0.5", detalle="SELECT 1")) == []
    assert len(m.evaluar(ev(TipoEvento.DB_QUERY, ip="9.9.9.9", detalle="SELECT 1"))) == 1
    assert m.evaluar(ev(TipoEvento.DB_QUERY, 10, ip="9.9.9.9", detalle="SELECT 1")) == []


def test_modelo_normaliza_ip_y_fecha():
    e = Evento(tipo=TipoEvento.LOGIN_OK, ip="::ffff:1.2.3.4", pais="mx", usuario="  ")
    assert e.ip == "1.2.3.4" and e.pais == "MX" and e.usuario is None and e.fecha.tzinfo is not None
    assert Evento(tipo=TipoEvento.LOGIN_OK, ip="no-es-ip").ip is None
