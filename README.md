# Punto de Venta — Arquitectura SOA

Sistema de punto de venta para una tienda de abarrotes, desarrollado con **Flutter (Web y Android)**, **Node.js/Express**, **FastAPI**, **PostgreSQL en Supabase**, **MongoDB Atlas**, **Firebase Authentication** e inteligencia artificial mediante **Groq** y **MongoDB Atlas Vector Search**.

> **Estado (noviembre de 2026):** los componentes principales funcionan en pruebas locales. Esta documentación distingue lo comprobado de lo pendiente. Las cantidades de productos, ventas y dinero son datos de prueba y cambian con el uso.

## Funcionalidades actuales

- Catálogo público y catálogo del cliente; búsqueda, categorías, imágenes, carrito/lista y disponibilidad.
- Autenticación Firebase y administración de usuarios y roles: administrador, superadministrador, vendedor, empleado, consultor y cliente, según la ruta.
- Inventario y productos (altas, edición y desactivación), ventas, historial, apartados, fiados, solicitudes, alertas y proveedores.
- Operación del catálogo e inventario en **PostgreSQL (Supabase)**, con rutas de compatibilidad y corte operativo configurables en Node.js.
- **MongoDB Atlas** para registros de usuarios/roles, historial anterior y vectores semánticos.
- Búsqueda inteligente: **Sentence-Transformers `all-MiniLM-L6-v2`**, embeddings de **384 dimensiones**, colección `punto_de_venta.productos_vectores`, índice `vector_index` de tipo `vectorSearch`.
- Sincronización periódica de productos PostgreSQL → embeddings MongoDB Atlas, sin modificar inventario; comprobada con hilo activo y revisiones sucesivas sin errores. Requiere que FastAPI siga ejecutándose.
- Agente interno con Groq y herramientas de solo lectura: productos, stock bajo, resumen de ventas y consultas de fiados/apartados.
- Reporte histórico de lectura que reúne ventas PostgreSQL y MongoDB, evitando duplicaciones identificadas por referencias de migración.

### Alcances y limitaciones conocidos

- Los **resúmenes consolidados** leen información de ambas bases; **no migran físicamente** las ventas antiguas ni vuelven a descontar stock.
- Los **apartados pendientes no equivalen automáticamente a deuda exigible**. Sin una tabla fiable de abonos, los pagos parciales no se pueden reconstruir con precisión.
- Algunas descripciones y marcas históricas tienen caracteres mal codificados (`GenÃ©rica`, `AzÃºcar`). La corrección visual no reemplaza una limpieza de los registros origen.
- Verificar permisos con **usuarios Firebase reales** antes de publicar; una prueba de Swagger que acepta `rol` en JSON no sustituye la autorización de Node.js.
- Pendiente o por validar según el anteproyecto: **Whisper (voz)**, publicación de FastAPI en **Google Cloud Run**, actualización y validación de Node.js en **Render**, pruebas Android, reportes descargables completos, **Open Food Facts**, **Stripe en modo prueba** y casos de prueba finales.

## Arquitectura

```text
Flutter Web / Android
  │ Firebase ID token: Authorization: Bearer <token>
  ▼
Node.js + Express (backend/, :3000)
  ├── Firebase / autorización por roles
  ├── MongoDB Atlas: usuarios, roles, historial, solicitudes
  ├── PostgreSQL Supabase: operaciones e inventario (modo corte)
  └── llamadas internas con X-Internal-Api-Key
         ▼
FastAPI (microservicio-python/, :8000)
  ├── PostgreSQL Supabase: productos, existencias y reportes
  ├── Sentence-Transformers → 384 dimensiones
  ├── MongoDB Atlas Vector Search (vector_index)
  ├── sincronización automática de vectores
  └── Groq: agente interno y herramientas de consulta
```

> **Nota arquitectónica:** el anteproyecto prevé ventas y pagos en Node/Mongo y productos/reportes/IA en FastAPI/PostgreSQL. El corte operativo `PG_CORTE_HABILITADO=true` usado durante las pruebas registra operaciones en PostgreSQL; la conciliación y el despliegue definitivo deben documentar esta diferencia, sin habilitar simultáneamente dos escritores de inventario.

## Estructura del repositorio

```text
Punto-De-Venta/
├── README.md
├── backend/
│   ├── server.js
│   ├── package.json
│   ├── config/
│   ├── middleware/
│   └── routes/
│       ├── fastapi.routes.js
│       ├── agente.routes.js
│       └── ...
├── microservicio-python/
│   ├── main.py
│   ├── requirements.txt
│   ├── agente_interno.py
│   ├── embeddings.py
│   ├── sincronizacion_automatica.py
│   ├── sincronizar_vectores.py
│   ├── comprobar_vectores.py
│   └── auditar_fuentes_agente.py
└── frontend/
    ├── pubspec.yaml
    ├── lib/
    │   ├── main.dart
    │   ├── screens/
    │   │   └── agente_interno_screen.dart
    │   └── services/
    └── android/ web/ ...
```

Algunos archivos son herramientas de desarrollo/auditoría; su presencia depende de haber integrado las actualizaciones. **Publica el código ya consolidado en estas carpetas, no todos los ZIP de parches.**

## Requisitos para instalación local (Windows + PowerShell)

- Node.js y npm compatibles con `backend/package.json`.
- Flutter SDK, Chrome, Android SDK si se usará Android.
- Python **3.11** con entorno virtual en `microservicio-python/.venv`.
- Acceso a MongoDB Atlas, Supabase y Firebase del proyecto.
- Cuenta/API key de Groq; para búsqueda vectorial, índice de Atlas configurado.
- Certificado TLS de Supabase cuando sea requerido por la conexión de PostgreSQL.
- Internet que permita conectar a MongoDB Atlas y Supabase. En las pruebas, una red escolar bloqueaba conexiones y se utilizó otra red.

### 1. Clonar y preparar Node.js

```powershell
 git clone <URL_DE_TU_REPOSITORIO>
 cd Punto-De-Venta\backend
 npm install
```

Crea `backend/.env` **localmente**, sin subirlo a Git. Configura, según los módulos activos:

```dotenv
PORT=3000
MONGO_URI=<URI_PRIVADA_DE_MONGODB_ATLAS>
PGHOST=<HOST_DE_SUPABASE>
PGPORT=5432
PGDATABASE=postgres
PGUSER=<USUARIO_POSTGRES>
PGPASSWORD=<CONTRASENA_PRIVADA>
PGSSL=true
PG_CORTE_HABILITADO=true
FASTAPI_URL=http://127.0.0.1:8000
INTERNAL_API_KEY=<SECRETO_ALEATORIO_LARGO_IDENTICO_EN_AMBOS_SERVICIOS>
GROQ_API_KEY=<CLAVE_PRIVADA_GROQ_SI_LA_USA_NODE>
```

Mantén también **las variables Firebase y otras configuraciones que ya usa tu backend**; comprueba los nombres en `backend/config/` y `backend/.env` actual. No reemplaces un `.env` funcional por el ejemplo sin revisar.

### 2. Preparar FastAPI

```powershell
cd "C:\Users\Brand\Downloads\Punto-De-Venta\microservicio-python"
py -3.11 -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
```

`requirements.txt` reúne las **dependencias directas de Python**; `pip` instalará automáticamente las transitivas. Usa Python 3.11. No es un bloqueo exacto de versiones: para reproducibilidad estricta se necesitaría fijar un archivo de lock probado con el repositorio final.

**No existe un `requirements.txt` que instale Node.js, Flutter y Python a la vez:** `backend/package.json` instala paquetes Node con `npm install`, `frontend/pubspec.yaml` instala paquetes Flutter con `flutter pub get`, y `microservicio-python/requirements.txt` instala paquetes Python con `pip install -r requirements.txt`. No necesitas un `.ps1`.

Crea `microservicio-python/.env` local:

```dotenv
INTERNAL_API_KEY=<MISMA_CLAVE_QUE_BACKEND>
GROQ_API_KEY=<CLAVE_PRIVADA_GROQ>
GROQ_MODEL=openai/gpt-oss-120b
SYNC_VECTORES_HABILITADA=true
SYNC_VECTORES_INTERVALO=30
MONGO_DB_NAME=punto_de_venta
# Si no se carga desde backend/.env, configura aquí también MONGO_URI y PG*.
# PGSSLROOTCERT=<RUTA_AL_CERTIFICADO_SSL_SI_APLICA>
```

En local, `main.py` intenta leer también `../backend/.env` sin sobrescribir valores ya definidos en el `.env` de Python. Si despliegas los servicios por separado, **cada uno necesita sus propias variables de entorno**, sin depender del directorio del otro.

### 3. Preparar Flutter

```powershell
cd "C:\Users\Brand\Downloads\Punto-De-Venta\frontend"
flutter pub get
```

Conserva la configuración Firebase del proyecto (por ejemplo `lib/firebase_options.dart` y la configuración necesaria de Android/Web); genera de nuevo los archivos propios de Firebase si el entorno lo requiere. **Nunca subas claves de servicio privadas.**

### 4. Ejecutar los 3 servicios en terminales distintas

**Terminal 1: FastAPI**

```powershell
cd "C:\Users\Brand\Downloads\Punto-De-Venta\microservicio-python"
.\.venv\Scripts\python.exe -m uvicorn main:app --host 127.0.0.1 --port 8000
```

**Terminal 2: Node.js**

```powershell
cd "C:\Users\Brand\Downloads\Punto-De-Venta\backend"
$cert = Get-ChildItem .\certs -File -ErrorAction SilentlyContinue | Where-Object { $_.Extension -in '.crt','.pem','.cer' } | Select-Object -First 1 -ExpandProperty FullName
if ($cert) { $env:NODE_EXTRA_CA_CERTS = $cert }
$env:PG_CORTE_HABILITADO = 'true'
node server.js
```

**Terminal 3: Flutter Web**

```powershell
cd "C:\Users\Brand\Downloads\Punto-De-Venta\frontend"
flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:3000
```

En Android, `localhost` apunta al propio teléfono/emulador; usa una URL accesible desde ese dispositivo (por ejemplo la API desplegada), configurada con `--dart-define=API_BASE_URL=...`.

**No inicies dos instancias de Uvicorn en el mismo puerto 8000.** Si aparece Windows `Errno 10048`, el puerto ya está en uso.

## Verificación rápida

| Comprobación | Dirección / comando | Esperado |
|---|---|---|
| Node | `http://localhost:3000/` | `status: Online` |
| FastAPI | `http://127.0.0.1:8000/salud` | `postgresql: conectado` |
| Node → FastAPI | `http://localhost:3000/api/fastapi/salud` | `exito: true` |
| Swagger | `http://127.0.0.1:8000/docs` | Endpoints listados |
| Vector Search | `POST /busqueda/semantica` con header interno | `200`, productos y similitud |
| Estado sync | `GET /sync-vectores/estado` con header interno | `hilo_vivo: true`, ejecuciones crecen |
| Agente interno | Flutter autenticado → `/api/agente` | inventario, reportes según rol |
| Auditoría consolidada | `python auditar_fuentes_agente.py` en entorno virtual | desglose PG/Mongo, fiados/apartados |

Endpoints principales de FastAPI: `GET /salud`, `GET /productos`, `GET /productos/total`, `POST /busqueda/semantica`, `GET /sync-vectores/estado`, `POST /sync-vectores/ejecutar`, `POST /agente`. Los endpoints internos requieren `X-Internal-Api-Key` donde está configurada esa protección.

Para consultar el agente **desde Flutter**, se usa `POST http://localhost:3000/api/agente` con **token Firebase**. **No** se debe colocar `INTERNAL_API_KEY` dentro de Flutter.

## Datos e inicialización de Atlas

- Base `punto_de_venta`, colección `productos_vectores`.
- Campo `embedding`: arreglo de **384 números**.
- Search Index de tipo **Vector Search** llamado `vector_index`, con:

```json
{
  "fields": [
    {"type": "vector", "path": "embedding", "numDimensions": 384, "similarity": "cosine"}
  ]
}
```

La carga inicial se hizo desde el catálogo de Supabase. Para actualizarlo normalmente basta dejar FastAPI encendido: el hilo de sincronización revisa cambios cada 30 segundos. Para revisar, usa `comprobar_vectores.py` o el endpoint de estado. **No ejecutes scripts de migración/restauración de base de datos en un entorno con datos reales sin respaldos.**

## Seguridad y roles

- Flutter entrega el **ID token de Firebase** a Node.js; Node valida el token y el rol del usuario en rutas protegidas.
- Node.js es el intermediario autorizado hacia FastAPI mediante `INTERNAL_API_KEY`, que debe ser la misma en ambos servicios.
- Las herramientas del agente son de **solo lectura**; no deben alterar precios, stock ni movimientos financieros.
- Configuración inicial: administración/consultoría pueden ver reportes autorizados; vendedor/empleado pueden consultar existencias, pero no reportes financieros; cliente usa el chatbot público/autenticado correspondiente y **no** el agente interno.
- **Validar con cuentas reales de los distintos roles** antes de publicar. Las pruebas de FastAPI con `"rol": "administrador"` son funcionales, no sustituyen esa validación de seguridad.
- No publiques `.env`, tokens, certificados privados, archivos de cuenta de servicio, contraseñas, logs con claves ni respaldos. Una `INTERNAL_API_KEY` fue expuesta durante pruebas; **rótala en ambos servicios antes de publicar**.
- Restringe acceso de red y CORS para producción; proteger Swagger/endpoints de administración y evitar exposición directa de secretos de servicio.

## Publicación / Git

El código fuente consolidado debe subirse a Git; las credenciales y datos quedan en sus respectivos servicios.

```powershell
cd "C:\Users\Brand\Downloads\Punto-De-Venta"
git status
git add README.md backend frontend microservicio-python
git status
git diff --cached --stat
git commit -m "Actualiza SOA: FastAPI, catalogo PG, busqueda vectorial y agente Groq"
git push origin main
```

**Antes de `git add` verifica que exista `.gitignore` y que no se estén incluyendo `.env`, `.venv`, `node_modules`, certificados ni respaldos.** Si tu rama no se llama `main`, usa la rama correcta. Si un secreto fue confirmado en un commit anterior, ignorarlo ahora no lo borra del historial: hay que rotarlo y limpiar el historial según corresponda.

### Despliegue (pendiente de validar extremo a extremo)

1. **Render (Node.js):** configurar variables `MONGO_URI`, `PG*`, `INTERNAL_API_KEY`, `FASTAPI_URL` (URL pública/privada alcanzable de Cloud Run), Firebase, y TLS de Supabase. No usar `127.0.0.1:8000` cuando FastAPI esté en otro servicio.
2. **Google Cloud Run (FastAPI):** publicar contenedor Python, configurar `PORT` y ejecutar Uvicorn en `0.0.0.0:$PORT`; inyectar variables/secretos de Groq, Supabase, Mongo y clave interna. Gestionar certificados y credenciales mediante secretos, no archivos locales del repositorio.
3. **Sincronización en nube:** los hilos periódicos de una instancia de Cloud Run no garantizan ejecución continua (la instancia puede suspenderse o escalar). Evaluar **Cloud Scheduler + endpoint autenticado / Cloud Run Jobs** para sincronización fiable; evitar varios sincronizadores concurrentes.
4. **Flutter:** compilar con la URL **real** de Render y validar Firebase/orígenes autorizados, CORS, cliente, roles y Android.
5. **Datos:** preparar respaldos de Supabase y MongoDB Atlas antes de migrar, restaurar o hacer un corte operativo.

## Próximos pasos

1. Validar roles con usuarios reales y pruebas de acceso denegado.
2. Implementar Whisper (consultas de voz) e integrar audio en Flutter.
3. Completar exportaciones Excel/PDF con logotipo y conciliar contabilidad de abonos cuando haya movimientos fiables.
4. Integrar Open Food Facts y Stripe **solo en modo prueba** si siguen formando parte del alcance aprobado.
5. Publicar Cloud Run y Render; ejecutar pruebas de aceptación Web y Android.

---

**Documento:** actualizado respecto al README original «Inventario App» para reflejar los avances reales del proyecto SOA. No contiene contraseñas, URI privadas ni tokens.
