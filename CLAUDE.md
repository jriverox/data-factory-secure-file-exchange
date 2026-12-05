# PoC — Envío sas-cobranzas → banco1 con descifrado

Este archivo es el brief para Claude Code. Cópialo como `CLAUDE.md` en la raíz de una carpeta vacía (será el repo de GitHub) y arranca con: *"Lee CLAUDE.md y ejecuta la Fase 0"*.

## 1. Objetivo

Validar, en una suscripción personal y por menos de **USD 12**, el camino de envío **sas-cobranzas → banco1** del diseño original (un banco que recibe los archivos en claro):

1. ADF lee la configuración del flujo (vía Logic App + Table Storage `Config`).
2. ADF recoge archivos **cifrados (CMS/S/MIME, DER)** de un SFTP y los copia a `envio-entrada/sas-cobranzas/banco1/`.
3. **ADF decide** si el flujo tiene pasos de cifrado (`pasosCifrado`). Si tiene, invoca la Logic App de encolado, que publica un mensaje claim-check en Service Bus. Si no, copia directo a `envio-listo`.
4. Una Azure Function (en lugar del microservicio AKS) descifra con la llave compartida de Key Vault **sin sacar la privada** (`unwrapKey`) y escribe en `envio-listo/sas-cobranzas/banco1/`.
5. `pl-entrega` se dispara por `BlobCreated` en `envio-listo` y deja el archivo en claro en la carpeta del SFTP de banco1.

**Objetivo secundario, tan importante como el primero: aprender Azure.** El usuario es arquitecto con 20+ años de experiencia, pero tiene poca práctica con Azure. Ver la sección 4 ("Modo aprendizaje") y la sección 5 ("Documentación en GitHub").

Además, la PoC debe dejar respuesta a dos pendientes del diseño:

- **P1.** ¿La llave importada con `exportable: false` queda usable para `unwrapKey` (opción A)?
- **P2.** ¿Key Vault acepta `RSA1_5` (PKCS#1 v1.5, el relleno por defecto de `openssl cms`) para abrir la llave de sesión?

## 2. Qué se simplifica respecto del diseño (y por qué)

| Diseño | PoC | Motivo |
|---|---|---|
| Logic Apps Standard (WS1) | Logic Apps **Consumption** | WS1 cobra ~USD 175/mes aunque no se use (~USD 5.8/día); Consumption cobra por acción y las primeras 4 000 son gratis |
| Microservicio en AKS + KEDA | **Azure Function** (Flex Consumption, Python) con trigger de Service Bus | Sin costo fijo; entra en la cuota gratuita |
| SHIR en VM / Managed VNet IR | **AutoResolve Azure IR** | SHIR exige VM; Managed VNet IR cobra USD 1/h por actividad de pipeline |
| Private endpoints, firewall/NAT, IP fija | Endpoints públicos + RBAC con identidades administradas | Costo y tiempo; no es lo que se valida |
| Tabla `Control`, estados, alertas, correo de resumen | **Omitidos** (sí se mantiene la tabla `Config`) | Pedido explícito; `Config` se mantiene porque es el corazón del pipeline parametrizado |
| Until de reintentos de listado, punto de control B, candado SFTP | Omitidos | No aportan a lo que se valida |
| Cuatro storage accounts | Tres: SFTP, datos, host de la Function | Mínimo funcional |
| Defender for Storage | No aplica | sas-cobranzas entrega cifrado (`llegaCifrado = true`), igual que en el diseño |

Lo que **no** se simplifica: ADF es el único orquestador (la decisión de cifrar/descifrar vive en ADF), las Logic Apps son servicios que ADF invoca, la Function no lee `Config` (todo viaja en el mensaje), y la privada nunca sale de Key Vault.

## 3. Decisiones confirmadas por el usuario

- Región: `eastus2`. Grupo de recursos: `rg-poc-bancos`. Sufijo único: 5 caracteres aleatorios en minúscula (`sfx`).
- IaC: **Bicep** + scripts `bash` con `az` CLI, con enfoque **"primero a mano, después en código"** (ver 4.1). Function en **Python 3.11**.
- ADF: pipelines diseñados en **ADF Studio** con integración Git al repo de GitHub; Bicep solo crea la factory, su identidad y su configuración de Git.
- Logic Apps: workflows diseñados en el **diseñador del Portal**; su JSON se exporta al repo y desde ahí Bicep los vuelve a desplegar.
- Contenido de prueba: lo más simple. `contenidoEsperado = "texto"`: cada archivo es un `.txt` cifrado directo con CMS, sin ZIP. No implementes `zipUnico` (queda anotado como diferencia con el formato real de sas-cobranzas).
- Fase 5 (`pl-entrega` al SFTP de banco1): **incluida**, es parte del alcance.

## 4. Modo aprendizaje (obligatorio)

El usuario quiere entender qué se hace y por qué, no solo tener algo que funcione. En cada paso:

1. **Antes de ejecutar**, explica en 3 a 6 líneas:
   - Qué recurso o configuración se crea y para qué sirve en el flujo.
   - Por qué se eligió esa opción (SKU, plan, tipo de autenticación) y qué alternativa se descartó.
   - Cuánto cuesta y qué lo hace subir.
   - Cómo se haría en producción, según la columna "Diseño" de la sección 2.
2. **Usa analogías prácticas**, como mesa de partes, precinto numerado o llave y chofer. Por ejemplo: la identidad administrada es un fotocheck que Azure le da al recurso y RBAC dice a qué puertas abre; el claim-check es dejar el paquete en un casillero y mandar solo el ticket.
3. **Después de ejecutar**, di qué mirar en el Portal de Azure para comprobarlo: hoja, pestaña y qué valor debería aparecer. El usuario aprende viendo el recurso, no solo la salida del CLI.
4. **Explica el código de IaC y de la Function** cuando lo escribas: los bloques importantes de cada `.bicep`, la expresión de cada actividad de ADF y cada paso de la Function. Sin repetir lo obvio.
5. **Conceptos nuevos**: la primera vez que aparezca un término de Azure, defínelo en una línea y agrégalo a `docs/glosario.md` (sección 5). Por ejemplo: resource group, managed identity, RBAC, data plane vs control plane, Integration Runtime, linked service, dataset, DIU, HNS, local user de SFTP, Flex Consumption, dead-letter, SAS, Key Vault RBAC vs access policies.
6. **Cuando algo falle**, explica la causa y cómo se diagnosticó (monitor de ADF, run history de la Logic App, Application Insights, métricas de Service Bus) antes de corregirlo. Depurar es parte del aprendizaje.
7. Ritmo: una fase a la vez. Al terminar cada fase, haz un resumen de 5 líneas ("qué aprendimos") y espera confirmación del usuario antes de seguir.

### 4.1 Método: primero a mano, después en código

Tu rol es de **instructor que guía**, no de conductor. El usuario maneja; tú indicas la ruta, explicas cada curva y corriges.

| Tipo de pieza | Cómo se construye | Por qué |
|---|---|---|
| Infraestructura base (storage, Key Vault, Service Bus, Function App) | 1) El usuario crea **el primer recurso de cada tipo en el Portal**, en `rg-poc-lab`, mientras tú le explicas cada opción del asistente. 2) Juntos lo pasan a Bicep, comparando cada propiedad con lo que eligió en el Portal. 3) Se borra `rg-poc-lab` y se despliega desde Bicep en `rg-poc-bancos` (primero `what-if`, luego el deploy). | Ver la misma decisión en el Portal y en el código es lo que la fija. Bicep queda como fuente de verdad |
| Pipelines de ADF | El usuario los arma en **ADF Studio** (modo Git), actividad por actividad, con tu guía. Cada cambio se guarda como commit en `adf/` del repo. | El diseñador y el monitor muestran entradas, salidas y expresiones; el JSON a mano no enseña eso |
| Workflows de Logic Apps | El usuario los arma en el **diseñador**. Al terminar, copia la "Code view" a `logicapps/*.json`, y Bicep los despliega con `loadJsonContent()`. | Mismo motivo. Desde la exportación, el JSON del repo manda: un deploy de Bicep pisa los cambios hechos a mano en el diseñador |
| Function | Se escribe y prueba **localmente** con Core Tools antes de desplegar (ver Fase 4). | Se aprende depurando paso a paso, no mirando logs de la nube |

**Regla "yo escribo primero".** En cada fase hay una pieza que escribe el usuario. Tú le das el objetivo, la documentación de Microsoft y pistas si se traba, y revisas su versión. No se la escribes salvo que te lo pida:

| Fase | Pieza del usuario |
|---|---|
| 1 | El módulo Bicep del storage de datos (`infra/modules/storage-data.bicep`) |
| 2 | El workflow `la-poc-config` completo en el diseñador |
| 3 | El `If Condition` sobre `pasosCifrado` y la `Copy` de la rama "no" |
| 4 | El paso `unwrap_key` contra Key Vault |
| 5 | El storage event trigger de `pl-entrega` |

**Higiene de lo creado a mano:** todo lo manual vive en `rg-poc-lab` y se borra al terminar la Fase 1. Al cerrar cada sesión, recuérdale al usuario revisar que no quede nada en ese grupo, en especial un storage con SFTP prendido.

## 5. Documentación en GitHub

La implementación se publica en un repositorio propio del usuario (cuenta `jriverox`). Al arrancar la Fase 0, pregunta el nombre del repo (sugerido: `azure-poc-intercambio-archivos-bancos`) y si será público o privado. Inicializa git y crea el repo con `gh`, solo con confirmación.

**Regla de confidencialidad:** este proyecto se inspira en un diseño real de un cliente, pero el repo es público y no debe revelarlo. No menciones al cliente, a sus sistemas, a bancos reales ni datos del proyecto original, ni en documentación, código, nombres de recursos, rutas, commits o capturas. Usa solo los nombres genéricos de este archivo: `sas-cobranzas` para el SaaS que deja los archivos, y `banco1` y `banco2` para los bancos. Si el usuario pega algo con nombres reales, avísale antes de guardarlo. Nunca subas secretos, contraseñas, `.pfx`, llaves ni outputs con URLs SAS. Este `CLAUDE.md` ya está saneado y puede versionarse.

Estructura de documentación:

```
README.md                     qué es, diagrama, cómo desplegar en 5 comandos, costo, teardown
docs/
  01-arquitectura.md          diagrama (Mermaid), componentes y por qué cada uno
  02-decisiones.md            tabla de decisiones (estilo ADR corto): decisión, alternativas, motivo, costo
  03-fase-0..5.md             una página por fase: qué se hizo, por qué, comandos, qué ver en el Portal, problemas encontrados
  04-pruebas-y-resultados.md  la tabla de la sección 11 con resultados reales y evidencias (run IDs, capturas)
  05-costos.md                estimado vs real (sacado de Cost Management al final)
  06-produccion.md            qué cambia para llevarlo a producción (Logic Apps Standard, AKS, private endpoints, SHIR, tabla Control)
  glosario.md                 términos de Azure aprendidos, una línea cada uno
```

- El diagrama va en Mermaid dentro del Markdown para que GitHub lo renderice.
- Commits pequeños por fase, con mensajes claros (`fase-2: logic apps config y encolado`).
- Cada `docs/03-fase-N.md` se escribe al cerrar esa fase, con lo que realmente pasó (incluidos errores y cómo se resolvieron), no lo planeado.
- Al final, propón un `docs/lecciones.md` de 10 puntos que sirva de base para un post en LinkedIn.

## 6. Reglas de trabajo para Claude Code

1. Antes de cualquier `az deployment` o comando que cree recursos con costo, muestra qué se crea y pide confirmación.
2. Nunca dejes SFTP habilitado al terminar una tarea: cobra **USD 0.30/h** mientras está activo, se use o no. Usa `scripts/sftp-on.sh` y `scripts/sftp-off.sh`.
3. No guardes secretos en el repo. Contraseñas SFTP y URLs de Logic Apps van a Key Vault. Agrega `.gitignore` para `*.pfx`, `*.key`, `out/`, `local.settings.json`.
4. Nada de shared keys ni connection strings donde haya identidad administrada (ADF, Logic Apps, Function → RBAC).
5. Cada fase termina con su verificación (sección 11) y con su página en `docs/` (sección 5). No avances si falla.
6. Al final, `scripts/99-teardown.sh` borra todo, pero solo se ejecuta cuando el usuario lo pida.
7. Respeta la sección 4.1: no generes de una vez lo que el usuario debe construir o escribir él. Si te pide "hazlo tú", hazlo, pero explícalo bloque por bloque.

## 7. Recursos

| Recurso | Nombre | SKU / ajuste clave |
|---|---|---|
| Storage SFTP (simula el SFTP de sas-cobranzas y el del banco) | `stpocsftp{sfx}` | StorageV2 LRS, **HNS = true**, SFTP apagado por defecto, containers `sas-cobranzas` (carpeta `salida/`) y `banco1` (carpeta `entrada/`) |
| Storage de datos | `stpocdata{sfx}` | StorageV2 LRS, containers `envio-entrada` y `envio-listo`, tabla `Config`, `allowSharedKeyAccess = false` |
| Storage host de la Function | `stpocfunc{sfx}` | StorageV2 LRS, container de deployment para Flex |
| Key Vault | `kv-poc-{sfx}` | Standard, modo RBAC, purge protection **apagada** (para poder purgar al final) |
| Data Factory | `adf-poc-{sfx}` | System-assigned MI, AutoResolve IR |
| Logic App (Consumption) | `la-poc-config` | System-assigned MI, trigger HTTP |
| Logic App (Consumption) | `la-poc-encolado` | System-assigned MI, trigger HTTP |
| Service Bus | `sb-poc-{sfx}` | **Basic**, cola `transformacion`, `maxDeliveryCount = 3` |
| Function App | `func-poc-cifrado-{sfx}` | **Flex Consumption**, Python 3.11, 2 048 MB, system-assigned MI |
| Application Insights | `appi-poc-{sfx}` | Workspace-based, para logs de la Function |

Usuarios locales SFTP (en `stpocsftp`): `sascobranzas` (home `sas-cobranzas`, permisos rwl sobre `sas-cobranzas`) y `banco1` (home `banco1`, permisos rwlc sobre `banco1`). El nombre del usuario local va sin guion porque Azure solo admite minúsculas y números; verifícalo en la documentación al crearlo. Autenticación por contraseña (Azure la genera; guárdala en Key Vault como `sftp-sas-cobranzas-password` y `sftp-banco1-password`). Usuario de conexión: `{cuenta}.{usuario}`.

## 8. RBAC

| Identidad | Rol | Alcance |
|---|---|---|
| ADF | Storage Blob Data Contributor | `stpocdata` |
| ADF | Key Vault Secrets User | `kv-poc` |
| `la-poc-config` | Storage Table Data Reader | `stpocdata` |
| `la-poc-encolado` | Azure Service Bus Data Sender | `sb-poc` |
| Function | Azure Service Bus Data Receiver | `sb-poc` |
| Function | Storage Blob Data Contributor | `stpocdata` |
| Function | **Key Vault Crypto User** (para `unwrapKey`) | `kv-poc` |
| Function | Roles que Flex exige sobre su storage host | `stpocfunc` |
| Usuario que despliega | Key Vault Administrator, Storage Table Data Contributor, Storage Blob Data Contributor | `rg-poc-bancos` |
| Usuario que despliega (para correr la Function local) | Azure Service Bus Data Receiver, Key Vault Crypto User | `sb-poc`, `kv-poc` |

## 9. Datos

### 9.1 Tabla `Config` (point queries, nunca scans)

Conexiones (`PartitionKey = CONN`):

| RowKey | tipo | host | puerto | usuario | secretoPassword |
|---|---|---|---|---|---|
| `sftp-sas-cobranzas` | sftp | `stpocsftp{sfx}.blob.core.windows.net` | 22 | `stpocsftp{sfx}.sascobranzas` | `sftp-sas-cobranzas-password` |
| `sftp-banco1` | sftp | `stpocsftp{sfx}.blob.core.windows.net` | 22 | `stpocsftp{sfx}.banco1` | `sftp-banco1-password` |

Flujos:

| Campo | Flujo A (con descifrado) | Flujo B (copia directa, control) |
|---|---|---|
| PartitionKey | `sas-cobranzas_banco1` | `sas-cobranzas_banco2` |
| RowKey | `ENV_DebitoAutomatico_Cobro_poc` | `ENV_DebitoAutomatico_Cobro_poc` |
| sistema / banco / direccion | `sas-cobranzas` / `banco1` / `ENV` | `sas-cobranzas` / `banco2` / `ENV` |
| conexionOrigen | `sftp-sas-cobranzas` | `sftp-sas-cobranzas` |
| rutaOrigen | `salida` | `salida-banco2` |
| patronNombre | `COBRO_*.txt` | `COBRO_*.txt` |
| extensionesPermitidas | `.txt` | `.txt` |
| tamanoMaximoBytes | `10485760` | `10485760` |
| minutosSinModificar | `1` | `1` |
| llegaCifrado | `true` | `true` |
| contenidoEsperado | `texto` | (vacío) |
| pasosCifrado | `[{"orden":1,"accion":"descifrar","llave":"cifrado-compartido-dev"}]` | `[]` |
| rutaEntrada / rutaListo | `sas-cobranzas/banco1` | `sas-cobranzas/banco2` |
| conexionDestino / rutaDestino | `sftp-banco1` / `entrada` | `sftp-banco1` / `entrada-banco2` (de relleno: la Fase 5 solo entrega el flujo A) |
| activo | `true` | `true` |

`pasosCifrado` se guarda como string JSON. ADF hace `json()` sobre él.

### 9.2 Mensaje de Service Bus (claim-check)

Mismo esquema del diseño, sin `registro` (no hay tabla Control):

```json
{
  "version": "1.0",
  "direccion": "envio",
  "flujo": { "partitionKey": "sas-cobranzas_banco1", "rowKey": "ENV_DebitoAutomatico_Cobro_poc" },
  "origen": { "contenedor": "envio-entrada", "ruta": "sas-cobranzas/banco1/COBRO_20261127_001.txt", "etag": "0x8DC..." },
  "destino": { "contenedor": "envio-listo", "ruta": "sas-cobranzas/banco1/COBRO_20261127_001.txt" },
  "pasos": [ { "orden": 1, "accion": "descifrar", "llave": "cifrado-compartido-dev" } ],
  "contenidoEsperado": "texto",
  "corridaId": "<pipeline().RunId>"
}
```

`MessageId` = `{flujo.partitionKey}|{flujo.rowKey}|{origen.ruta}` (Basic no deduplica, pero deja la clave determinista lista).

## 10. Fases

### Fase 0 — Prerrequisitos y guardas de costo

- Verifica `az`, `bicep`, `func` (Azure Functions Core Tools v4), `python3.11`, `openssl`, `jq`, `gh`, y en VS Code las extensiones Bicep y Azure Functions. Si falta algo, dilo; no instales sin preguntar.
- Crea el repo de GitHub en esta fase: la integración Git de ADF (Fase 3) lo necesita.
- Registra proveedores: `Microsoft.DataFactory`, `Microsoft.Logic`, `Microsoft.ServiceBus`, `Microsoft.Web`, `Microsoft.KeyVault`, `Microsoft.EventGrid` (este último solo para la Fase 5).
- Crea el grupo de recursos y un **budget de USD 12** sobre él con alertas al 50, 80 y 100 % al correo del usuario (pregúntalo).
- Estructura del repo:

```
infra/            main.bicep + módulos (storage, kv, sb, adf, logicapps, function)
adf/              raíz de la integración Git de ADF (la escribe ADF Studio al guardar)
logicapps/        Code view exportada de cada workflow (config, encolado)
function/         function_app.py, cms.py, requirements.txt, host.json
scripts/          00..07, sftp-on.sh, sftp-off.sh, 99-teardown.sh
test-data/        generados (gitignored)
```

### Fase 1 — Infraestructura base y llave compartida

1. **A mano (laboratorio):** en `rg-poc-lab`, el usuario crea desde el Portal un storage con HNS y SFTP, un Key Vault en modo RBAC, un namespace de Service Bus Basic con su cola y una Function App Flex Consumption. Antes de cada "Crear", explica cada pestaña del asistente y qué opciones importan para la PoC. Después, el usuario abre "Export template" o "JSON View" para ver cómo Azure describe lo que acaba de crear.
2. **En código:** `infra/main.bicep` con todo lo de la sección 7 y el RBAC de la sección 8, excepto los pipelines de ADF y los workflows (van en las fases 2 y 3). El módulo del storage de datos lo escribe el usuario (4.1). Muestra el visualizador de Bicep de VS Code y corre `az deployment group what-if` antes del deploy; explica cada línea del resultado.
3. Borra `rg-poc-lab`.
4. `scripts/02-cert.sh`, igual que el procedimiento del diseño:
   - Genera con `openssl` un certificado autofirmado RSA 2048, key usage `keyEncipherment, dataEncipherment`, validez 1 año.
   - Empaqueta en PFX e **importa** en Key Vault como certificado `cifrado-compartido-dev` con política `exportable: false`.
   - Exporta solo la pública a `test-data/compartido.pem` (es lo que usa sas-cobranzas para cifrar).
   - Borra el PFX y la privada de disco.
5. Crea los usuarios locales SFTP, guarda las contraseñas en Key Vault y deja SFTP **apagado**.
6. Carga la tabla `Config` (sección 9.1) con `scripts/03-seed-config.sh` y muéstrala en el Storage browser del Portal.

### Fase 2 — Logic Apps de servicio

Bicep crea cada Logic App con su identidad administrada y su RBAC, con un workflow mínimo (solo el trigger). El usuario arma los workflows en el diseñador. Al terminar cada uno, se exporta la Code view a `logicapps/` y se vuelve a desplegar desde Bicep, para comprobar que el repo puede reproducirlo. Prueba cada workflow con "Run with payload" antes de seguir.

`la-poc-config` (trigger HTTP POST `{ "pk": "...", "rk": "..." }`), escrito por el usuario:

- Tres acciones HTTP GET a la Table REST API con **autenticación Managed identity** (audiencia `https://storage.azure.com/`), headers `Accept: application/json;odata=nometadata` y `x-ms-version: 2020-12-06`:
  - `Config(PartitionKey='{pk}',RowKey='{rk}')`
  - `Config(PartitionKey='CONN',RowKey='{conexionOrigen}')`
  - `Config(PartitionKey='CONN',RowKey='{conexionDestino}')`
- Responde `200` con `{ "flujo": {...}, "conexionOrigen": {...}, "conexionDestino": {...} }`. Si el flujo no existe, `404`.

`la-poc-encolado` (trigger HTTP POST con el mensaje de 9.2):

- Valida campos obligatorios; si falta alguno, `400`.
- HTTP POST a `https://sb-poc-{sfx}.servicebus.windows.net/transformacion/messages` con Managed identity (audiencia `https://servicebus.azure.net`), `Content-Type: application/json` y header `BrokerProperties: {"MessageId":"..."}`.
- Responde `202`.

Guarda las callback URLs (con firma SAS) en Key Vault como `la-config-url` y `la-encolado-url`.

### Fase 3 — Data Factory `pl-recoleccion-envio`

Bicep crea la factory con su identidad, su RBAC y `repoConfiguration` hacia el repo de GitHub (rama `main`, carpeta raíz `/adf`). Si la integración Git desde Bicep da problemas, configúrala desde ADF Studio y explica la diferencia. El usuario construye todo lo siguiente en ADF Studio, en este orden: linked services → datasets → pipeline actividad por actividad. Después de cada actividad nueva, corre **Debug** y revisa en la salida de la actividad qué devolvió. Al final, **Publish**: `create-run` y los triggers usan la versión publicada, no la rama.

Linked services:

- `ls_kv` (Key Vault, MI).
- `ls_sftp` **parametrizado** (`host`, `port`, `userName`, `secretName`); password desde `ls_kv` con `secretName` parametrizado.
- `ls_blob_data` (`stpocdata`, MI).

Datasets binarios parametrizados (`ds_sftp_bin`, `ds_blob_bin`) con `folderPath` y `fileName` como parámetros.

Pipeline, parámetros `flujoPK` y `flujoRK`:

1. `Web` a Key Vault (MSI, recurso `https://vault.azure.net`) para leer `la-config-url`; `secureOutput = true`.
2. `Web` POST a esa URL con `{pk, rk}` → `ObtenerConfig`.
3. `If` `activo = false` → termina con éxito y nada más.
4. `Get Metadata` sobre `ds_sftp_bin` en `rutaOrigen`, campo `childItems`, con `modifiedDatetimeEnd = utcNow() - minutosSinModificar`. Si el conector no aplica el filtro sobre `childItems`, usa un `Get Metadata` por archivo con `lastModified` dentro del ForEach y salta los "frescos".
5. `Filter` (Capa 1): `type = File`, extensión en `extensionesPermitidas` y nombre que cumple `patronNombre` (ADF no tiene regex: implementa el comodín `PREFIJO_*.ext` con `startsWith` y `endsWith`).
6. `ForEach` (paralelo, `batchCount = 4`):
   1. `Copy` binaria SFTP → `envio-entrada/{rutaEntrada}/{name}`. **`dataIntegrationUnits = 2`** (abarata cada copia). Si el SFTP de Blob rechaza lecturas por chunks, activa `disableChunking`.
   2. `Get Metadata` del blob copiado (`contentMD5`, `size`, `lastModified`): queda como "punto de control A", solo para mostrar en el monitor.
   3. `If` `length(json(pasosCifrado)) > 0`:
      - **Sí:** `Web` a Key Vault por `la-encolado-url` (una sola vez, fuera del ForEach si es posible) y `Web` POST a la Logic App de encolado con el mensaje de 9.2.
      - **No:** `Copy` `envio-entrada` → `envio-listo` con `validateDataConsistency = true`.

Trigger: crea un `schedule trigger` **detenido** (documentación del patrón). Las pruebas se lanzan por demanda con `az datafactory pipeline create-run` (`scripts/06-run.sh`), que además espera y muestra el estado de cada actividad.

### Fase 4 — Function de descifrado

Escalera de aprendizaje, en este orden:

1. **Entender CMS a mano:** descifra un archivo de prueba con `openssl cms -decrypt` usando una llave de laboratorio local (no la de Key Vault). Inspecciona la estructura con `openssl cms -cmsout -print`: dónde está la llave de sesión envuelta y qué algoritmos declara.
2. **Python local con llave local:** `function/cms.py` descifra el mismo archivo con `asn1crypto` + `cryptography`, con un test en `pytest`.
3. **Cambiar a Key Vault:** reemplaza el descifrado RSA local por `unwrap_key` contra Key Vault, con la credencial del usuario (`az login`). Este paso lo escribe el usuario (4.1).
4. **Function local:** `func start` con el trigger de Service Bus apuntando a la cola real. Encola un mensaje a mano (Service Bus Explorer del Portal) y sigue la ejecución en la consola.
5. **Desplegar** a Flex Consumption y repetir la prueba con la identidad administrada.

Borra la llave de laboratorio local al terminar el paso 2.

`function/function_app.py` (modelo v2 de Python):

- Trigger de Service Bus sobre `transformacion`, conexión por identidad (`ServiceBusConnection__fullyQualifiedNamespace`).
- Lee el blob de `origen` con su `etag` (si cambió, falla: el claim-check ya no es válido).
- Por cada paso en orden:
  - `descifrar`:
    1. Capa 2, antes: parsea con `asn1crypto.cms` y exige `ContentInfo` de tipo `enveloped_data`. Si no lo es, error de validación.
    2. Toma el `KeyTransRecipientInfo`, lee `encrypted_key` y el algoritmo: `rsaes_pkcs1v15` → `RSA1_5`; `rsaes_oaep` → `RSA-OAEP` o `RSA-OAEP-256` según el hash.
    3. `CryptographyClient(<kid de la llave del certificado>, DefaultAzureCredential()).unwrap_key(alg, encrypted_key)` → llave de sesión. **La privada nunca se descarga.**
    4. Descifra el contenido con `cryptography`: AES-256/192/128-CBC y también 3DES-CBC (el diseño anota que algún banco podría usarlo). Quita el padding PKCS#7.
    5. Capa 2, después: `texto` = decodifica como UTF-8 o Latin-1 y no tiene bytes NUL. (`zipUnico` queda fuera de alcance; si llega ese valor, error de validación.)
  - `cifrar`: déjalo implementado solo si sobra tiempo (`cryptography.hazmat.primitives.serialization.pkcs7`, solo con la pública). Si no, lanza `NotImplementedError`.
- Escribe `destino` con `Content-MD5` calculado (stage + commit de bloques, como en el diseño). Si el blob ya existe con el mismo MD5, termina OK (idempotencia ante reentregas).
- Cualquier error lanza excepción: Service Bus reintenta y, tras 3 entregas, el mensaje va a dead-letter.
- Loguea en Application Insights: archivo, algoritmo RSA detectado, algoritmo de contenido, bytes de entrada y salida, MD5. **Ese log es la evidencia de P1 y P2.**
- `requirements.txt`: `azure-functions`, `azure-identity`, `azure-keyvault-keys`, `azure-keyvault-certificates`, `azure-storage-blob`, `asn1crypto`, `cryptography`.
- Despliegue con `func azure functionapp publish`.

### Fase 5 — `pl-entrega` hacia el SFTP de banco1

- Se construye en ADF Studio. El trigger lo configura el usuario (4.1). Explica antes qué es Event Grid y por qué ADF lo necesita para este tipo de trigger.
- Storage event trigger `BlobCreated` en `stpocdata`, `blobPathBeginsWith = /envio-listo/blobs/sas-cobranzas/banco1/`; pasa `folderPath` y `fileName`, y `flujoPK` / `flujoRK` fijos.
- Lee la config con `la-poc-config`, copia `envio-listo` → SFTP `conexionDestino` en `rutaDestino/{fileName}`. Si el sink falla con el renombrado temporal, pon `useTempFileRename = false`.
- Requiere SFTP encendido durante la prueba.

## 11. Pruebas y criterios de aceptación

Scripts:

- `04-gen-test-files.sh N`: crea N archivos `COBRO_yyyymmdd_00k.txt` con 3 a 10 líneas aleatorias, guarda sus SHA-256 y los cifra **como sas-cobranzas**:
  `openssl cms -encrypt -binary -aes256 -outform DER -in claro -out cifrado compartido.pem`.
  Genera además dos casos negativos: `COBRO_..._bad.txt` (no es CMS) y `COBRO_..._x.pdf` (extensión no permitida).
- `05-upload.sh`: sube los cifrados a `sas-cobranzas/salida/` y una copia a `sas-cobranzas/salida-banco2/` **por la API de Blob** (`az storage blob upload --auth-mode login`); así no hace falta SFTP encendido para cargar.
- `06-run.sh <pk> <rk>`: enciende SFTP, ejecuta el pipeline, espera, **apaga SFTP**, muestra el resultado por actividad.
- `07-verify.sh`: descarga `envio-listo/sas-cobranzas/banco1/`, compara SHA-256 con los originales, cuenta mensajes activos y dead-letter de la cola y extrae de App Insights las líneas con el algoritmo RSA usado.

| # | Prueba | Resultado esperado |
|---|---|---|
| 1 | Flujo A con 5 archivos válidos | 5 en `envio-entrada` (cifrados) y 5 en `envio-listo` con SHA-256 idéntico al original |
| 2 | Caso `.pdf` | Descartado por el Filter, no se copia |
| 3 | Caso `_bad.txt` | Se copia a `envio-entrada`; tras 3 entregas queda en dead-letter; no aparece en `envio-listo` |
| 4 | Flujo B (`pasosCifrado = []`) | Copia directa a `envio-listo/sas-cobranzas/banco2/`, sin mensaje en Service Bus, contenido idéntico al cifrado de origen |
| 5 | Reejecutar el flujo A | La Function no duplica ni falla (idempotencia por MD5) |
| 6 | P1 y P2 | El log muestra `unwrapKey` con `RSA1_5` exitoso sobre una llave `exportable: false` |
| 7 | Entrega (Fase 5) | Los archivos en claro aparecen en `banco1/entrada/` del SFTP |

Al final, completa `docs/04-pruebas-y-resultados.md` con la tabla anterior, los run IDs de ADF y la respuesta a P1 y P2. Esas respuestas validan supuestos del diseño original.

## 12. Costo esperado (10 corridas, 5–7 archivos)

| Componente | Estimado |
|---|---|
| ADF: ~25 actividades por corrida, $1 por 1 000 runs; copias de ~1 min a 2 DIU ($0.25/DIU-h), redondeadas al minuto | USD 0.50–1.50 (más si hay muchos debug runs) |
| SFTP en Blob: USD 0.30/h encendido | USD 1–2 si solo se enciende durante las corridas; **USD 7.20 si queda un día entero** |
| Logic Apps Consumption | ~USD 0 (dentro de las 4 000 acciones gratis) |
| Service Bus Basic | ~USD 0 |
| Function Flex Consumption | ~USD 0 (cuota gratis de 100 000 GB-s y 250 000 ejecuciones en suscripciones de pago) |
| Key Vault, Storage, App Insights | < USD 0.20 |
| Laboratorio manual de la Fase 1 (`rg-poc-lab`), si se borra el mismo día | < USD 1 (casi todo es el SFTP prendido) |
| **Total** | **USD 3–5** |

El único riesgo real es dejar SFTP encendido. Le siguen los schedule triggers activos y una Logic App Standard creada por error.

## 13. Teardown

`scripts/99-teardown.sh`: apaga SFTP, detiene triggers, `az group delete -n rg-poc-bancos --yes`, purga el Key Vault eliminado (`az keyvault purge`) y borra `test-data/`. Al día siguiente, revisa en Cost Management que no queden cargos.
