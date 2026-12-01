"""Auditoria de solo lectura: PostgreSQL + MongoDB. No imprime credenciales."""
import json
import main
from agente_interno import _ventas_federadas, _cuentas_federadas

if __name__ == '__main__':
    for nombre, accion in (
        ('Ventas de los últimos 7 días', lambda: _ventas_federadas(main.conectar, 7)),
        ('Resumen de fiados y apartados', lambda: _cuentas_federadas(main.conectar)),
    ):
        print('\n###', nombre)
        print(json.dumps(accion(), ensure_ascii=False, indent=2, default=str))
