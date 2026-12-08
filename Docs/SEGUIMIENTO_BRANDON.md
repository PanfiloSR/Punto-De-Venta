# Seguimiento del proyecto — Punto de Venta SOA

**Referencia principal:** `Plan_Punto_de_Venta.pdf` (1 de diciembre de 2026).  
**Rama de integración:** `brandon`; trabajo paralelo: `quique`.  
**Actualizado al:** 1 de diciembre de 2026 (B1 verificado, B2 preparado).  
**Criterio:** no marcar «Completado» sin prueba y evidencia; no incluir contraseñas ni tokens en este documento.

## Diferencias con el anteproyecto

| ID | Diferencia | Estado | Cómo se cierra | Evidencia necesaria |
|---|---|---|---|---|
| D1 | Las ventas nuevas se registran en PostgreSQL, no en MongoDB | **En implementación** | Proyectar cada venta *confirmada* a MongoDB (`request_id` único, vendedor, cliente e ítems); conservar PostgreSQL como único escritor del inventario y reconciliar fallas | Una venta en ambas BD; reintentar con el mismo `request_id` no crea duplicados ni reduce más stock; reporte sin conteo doble |
| D2 | Faltan caducidades/proveedores completos y sus herramientas en el agente | Pendiente | Migración PostgreSQL, relación productos-proveedores, adaptador, alertas, consultas del agente y borrador sin envío | Producto con caducidad visible en alertas; agente responde con datos autorizados y genera borrador |
| D3 | FastAPI todavía no está demostrado en Cloud Run | Pendiente | Desplegar FastAPI y configurar Node en Render; resolver sincronización programada de vectores en nube | URLs públicas de ambos servicios, prueba REST y consulta del agente desde Flutter |

## Rama `brandon`

| ID | Trabajo | Estado al 01/12/2026 | Prueba de cierre |
|---|---|---|---|
| B1 | Instalación y conectividad: .venv, dependencias, certificado, Node, FastAPI y Flutter | **Completado** | `/salud` de FastAPI y `/api/fastapi/productos/total` responden; Flutter consulta datos |
| B2 | Ventas en MongoDB y vendedor, sin doble stock | **En implementación: paquete listo, falta prueba real** | Misma venta en PG y Mongo; vendedor y `request_id`; reintento idempotente; sin ventas duplicadas en reportes |
| B3 | Caducidades y proveedores completos en PostgreSQL | Pendiente | Crear/editar producto con fecha y proveedor y verlo en alerta y catálogo |
| B4 | Agente: caducidades, contactos permitidos y borrador de pedido | Pendiente | Tres preguntas reales con respuestas comprobables; sin envío automático |
| B5 | Whisper en Flutter Web y Android | Pendiente | Grabar voz, transcribir y obtener respuesta; ninguna clave en el cliente |
| B6 | Seguridad/autorización por roles | Parcial | Casos 200/401/403 con cuentas de prueba y revisión de rutas sensibles; claves rotadas |
| B7 | FastAPI Cloud Run + Node Render | Pendiente | Dos URLs públicas, comunicación REST y sincronización de vectores supervisada |
| B8 | Android físico y geocerca | Pendiente | Cobro permitido dentro de radio, rechazado fuera; cámara, GPS, offline y sincronización probados |

## Rama `quique` (independiente de las credenciales de Brandon)

| ID | Trabajo | Estado | Evidencia necesaria |
|---|---|---|---|
| Q1 | Open Food Facts por código de barras | Pendiente | Producto conocido, inexistente y desconexión; alta manual no bloqueada |
| Q2 | Stripe Checkout en modo Test y webhook | Pendiente | Pago exitoso, rechazo y reintento sin duplicar venta |
| Q3 | Interfaz de estado del pago en Flutter | Pendiente | Pantallas de pendiente, pagado y cancelado con datos de prueba |
| Q4 | Agente/pruebas defensivas de seguridad | Pendiente | Matriz de roles y reporte con entorno de prueba; sin exponer credenciales |
| Q5 | Reportes Excel/PDF con logotipo | Parcial | Archivo con totales conciliados y formato aprobado |
| Q6 | UML, SOLID, Trello, IEEE 829 y evidencias | Pendiente | Diagramas, historias, 3 pruebas de cliente y 3 de servidor, presentación |

## Orden de cierre acordado

1. **B1:** levantar tres servicios y verificar dependencias y conexiones. Guardar evidencia.
2. **D1/B2:** proyectar ventas a MongoDB después del COMMIT de PostgreSQL. Añadir reconciliación y probar idempotencia.
3. **D2/B3+B4:** completar el modelo de caducidades/proveedores y las herramientas del agente.
4. **B6+B5:** permisos de rol y entrada por voz.
5. **D3/B7:** despliegue de Cloud Run y conexión con Render; planificar sincronización de vectores fuera del hilo local.
6. **B8:** pruebas Android en dispositivo real.
7. Integrar de `quique` los módulos probados, revisar conflictos y cerrar entregables de rúbrica.

## Registro de comprobaciones

| Fecha | ID | Prueba y resultado real | Evidencia (captura, URL o commit) | Veredicto |
|---|---|---|---|---|
| 28–30/11/2026 | B1 parcial | Node inició en puerto 3000; FastAPI mostró errores de dependencias y falta de certificado en una instalación; Flutter Web funcionó en pruebas previas | Conversación del proyecto | Pendiente de repetir |
| 30/11/2026 | Ventas históricas | Auditoría mostró 9 ventas por MXN 662.62, de las cuales 2 estaban en PostgreSQL y 7 en MongoDB; cifra histórica, no actual garantizada | Salida de `auditar_fuentes_agente.py` compartida en el proyecto | Verificado en esa ejecución |

| 01/12/2026 | B1 | FastAPI `/salud`: PostgreSQL conectado; Node `/api/fastapi/productos/total`: 220 productos; sincronización Atlas: 220 activos; Flutter + Groq: 33 unidades de arroz; auditoría: 8 ventas, MXN 596.62 (2 PG, 6 Mongo) | Salidas y captura compartidas | **Completado** |
| 01/12/2026 | B2 preparado | Se construyó proyección Mongo posterior al COMMIT PostgreSQL, reconciliación con `request_id` y seis pruebas unitarias con datos simulados. | Paquete B2 | **Falta instalar y probar con las bases reales** |

**Observación abierta:** el agente afirmó que no había apartados pendientes al responder sobre ventas; la auditoría mostró tres apartados por MXN 188.38. Corregir en B4 para distinguir ventas pagadas de solicitudes pendientes.

**Reglas de seguridad y diseño:** no modificar las existencias desde MongoDB; no colocar secretos en Git; no agregar una segunda ruta que venda inventario; reusar `request_id` para idempotencia. La réplica a MongoDB se hace *después* de confirmar la transacción de PostgreSQL y debe poder reintentarse sin duplicados.

**Cómo actualizar este archivo:** al terminar una tarea, cambiar el estado, escribir la prueba ejecutada, su resultado real y el commit/captura. Guardarlo junto al PDF principal en el repositorio para que ambos integrantes y futuras conversaciones tengan la misma referencia.
