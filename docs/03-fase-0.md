# Fase 0 — Prerrequisitos y guardas de costo

## Qué se hizo

1. **Verificación de herramientas.** Se comprobó la presencia de `az` (2.90.0), Bicep CLI (0.49.2), Azure Functions Core Tools (4.17.0), `openssl` (3.5.9), `jq` (1.8.2), `gh` (2.106.0, autenticado como `jriverox`) y las extensiones de VS Code `ms-azuretools.vscode-bicep` y `ms-azuretools.vscode-azurefunctions`. Todo estaba instalado salvo `python3.11`.
2. **Python 3.11.** No estaba instalado (el sistema tenía 3.12/3.13/3.14/3.15 vía Homebrew). Se instaló con `brew install python@3.11` para que, al llegar a la Fase 4, `func start` emule el mismo runtime que usará la Function en la nube.
3. **Repositorio GitHub.** Ya existía `jriverox/data-factory-secure-file-exchange` (público), clonado en esta carpeta con un commit inicial. Se decidió reutilizarlo en vez de crear `azure-poc-intercambio-archivos-bancos`: el nombre ya es genérico y no revela al cliente original, y evita duplicar repos.
4. **Resource providers.** `Microsoft.DataFactory`, `Microsoft.Logic`, `Microsoft.ServiceBus`, `Microsoft.Web`, `Microsoft.KeyVault` y `Microsoft.EventGrid` ya estaban registrados en la suscripción (`Azure subscription 1`), sin acción pendiente.
5. **Resource group.** Se creó `rg-poc-bancos` en `eastus2` con `az group create`.
6. **Budget.** Se creó `budget-poc-bancos` de USD 12/mes sobre `rg-poc-bancos`, con notificaciones por correo a `jhony.rivero@gmail.com` al superar 50 %, 80 % y 100 % del gasto actual. La CLI de `az consumption budget create` (en preview, versión instalada) no expone `--notifications`, así que se creó con `az rest` llamando directo a la API de Cost Management (`Microsoft.Consumption/budgets`, `api-version=2023-05-01`).
7. **Estructura del repo.** Se crearon las carpetas `infra/modules`, `adf`, `logicapps`, `function`, `scripts`, `test-data`, `docs`, y un `.gitignore` que excluye secretos (`*.pfx`, `*.key`, `local.settings.json`), salidas (`out/`) y datos de prueba generados (`test-data/`).

## Qué ver en el Portal para comprobarlo

- **Resource Groups → `rg-poc-bancos`** → debe existir, vacío, en la región `East US 2`.
- **`rg-poc-bancos` → Cost Management → Budgets → `budget-poc-bancos`** → pestaña "Details": monto USD 12, periodo mensual, y en "Alerts" (o editando el budget) las tres reglas al 50/80/100 % con el correo configurado.
- **Subscriptions → `Azure subscription 1` → Resource providers** → filtrar por `DataFactory`, `Logic`, `ServiceBus`, `Web`, `KeyVault`, `EventGrid` → estado `Registered`.

## Problemas encontrados

- `az consumption budget create` (CLI 2.90, comando en preview) no tiene parámetro para notificaciones en esta versión. Se resolvió llamando a la REST API subyacente con `az rest --method put`, que sí acepta el bloque `notifications` completo.

## Qué aprendimos (resumen)

1. Un *resource group* no cuesta nada por sí mismo; es solo el contenedor que luego se borra entero.
2. Un *budget* es una alarma de gasto, no un límite: nunca corta ni bloquea, solo notifica.
3. El estado de los *resource providers* es por suscripción, no por resource group: hay que revisarlo una sola vez.
4. Cuando una CLI en preview no expone una opción (aquí, las notificaciones del budget), `az rest` permite llamar directo a la API REST de Azure sin esperar a que la CLI la soporte.
5. Mantener este repo con nombres genéricos (`sas-cobranzas`, `banco1`, `banco2`) desde el primer commit evita tener que sanear historial después.
