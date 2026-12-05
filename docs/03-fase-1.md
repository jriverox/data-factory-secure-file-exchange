# Fase 1 — Infraestructura base y llave compartida

## Qué se hizo

1. **Laboratorio manual (`rg-poc-lab`).** Se crearon a mano, desde el Portal, los primeros cuatro recursos: un storage account con Hierarchical Namespace y SFTP, un Key Vault en modo RBAC (sin purge protection), un namespace de Service Bus Basic con la cola `transformacion` (`maxDeliveryCount = 3`) y una Function App Flex Consumption (Python 3.11) con identidad administrada system-assigned.
2. **Bicep.** Se escribió `infra/main.bicep` y seis módulos en `infra/modules/`: `storage-sftp`, `storage-func`, `storage-data` (escrito por el usuario), `keyvault`, `servicebus` y `function` (este último con su Log Analytics workspace y Application Insights workspace-based). `main.bicep` agrega 10 asignaciones de rol RBAC: 5 para el usuario que despliega y 5 para la identidad de la Function (2 a nivel del resource group, 3 acotadas a storage accounts específicos).
3. Se generó el sufijo único `pb3ke`, fijado como valor por defecto del parámetro `sfx` en `main.bicep`.
4. Se validó con `az bicep build` y luego con `az deployment group what-if` contra `rg-poc-bancos` (30 cambios, todos `Create`, ningún `Modify`/`Delete`) antes de desplegar con `az deployment group create`. Despliegue exitoso: 9 recursos de nivel superior.
5. Se verificó que la identidad de la Function (`principalId` real) tiene asignados los 10 roles esperados, usando el `principalId` crudo en vez de la columna "Principal" de `az role assignment list` (que mostró el `appId` del service principal, no su `principalId` — mismo valor, dos formas de referirse al service principal, no es un error).
6. Se borró `rg-poc-lab`.
7. `scripts/02-cert.sh`: generó un certificado autofirmado RSA 2048 (`keyUsage = keyEncipherment,dataEncipherment`, validez 1 año), lo importó en Key Vault como `cifrado-compartido-dev` con política `exportable: false`, descargó la parte pública a `test-data/compartido.pem` directo desde Key Vault (no del archivo local) y borró el material privado del disco temporal.
8. Se crearon los usuarios locales SFTP `sascobranzas` (home `sas-cobranzas`, permisos `rwl`) y `banco1` (home `banco1`, permisos `rwlc`) en `stpocsftppb3ke`, con autenticación por contraseña generada por Azure. Las contraseñas se guardaron en Key Vault como `sftp-sas-cobranzas-password` y `sftp-banco1-password`, sin quedar en el repo ni en el historial de shell.
9. `scripts/03-seed-config.sh` cargó la tabla `Config` con las 2 conexiones y los 2 flujos (A con descifrado, B de control) descritos en la sección 9.1 del brief, usando `--auth-mode login` porque `stpocdatapb3ke` tiene `allowSharedKeyAccess: false`.

## Qué ver en el Portal para comprobarlo

- **`rg-poc-bancos` → Deployments → `fase1-infra-base`** → estado `Succeeded`, pestaña "Outputs" con los nombres de los 6 recursos principales.
- **`kv-poc-pb3ke` → Certificates → `cifrado-compartido-dev`** → pestaña "Issuance policy": `Exportable private key = No`.
- **`stpocsftppb3ke` → Data storage → SFTP** → los dos usuarios locales `sascobranzas` y `banco1`, cada uno con su home directory. El toggle de SFTP debe seguir en **Disabled**.
- **`stpocdatapb3ke` → Storage browser → Tables → Config`** → las 4 filas.
- **`kv-poc-pb3ke` → Secrets** → `sftp-sas-cobranzas-password`, `sftp-banco1-password` (sin ver el valor, solo que existen).

## Problemas encontrados

- `az consumption budget create` sin `--notifications` (Fase 0) — ya documentado en `docs/03-fase-0.md`.
- Al asignar RBAC a la Function sobre su propio storage (`stpocfunc`), usar `guid(storageFunc.outputs.id, ...)` como nombre/scope del `roleAssignment` falla en tiempo de compilación (`BCP120`): Bicep exige que `name` y `scope` de un `roleAssignment` sean calculables *antes* de desplegar, y un output de módulo no lo es. Se resolvió declarando un recurso `existing` (`storageFuncRef`) cuyo `name` se construye directo desde el parámetro `sfx` (determinístico), y usando ese recurso como `scope`.
- `az role assignment list` mostró el `appId` del service principal de la Function en la columna "Principal" en vez de un nombre legible; se confirmó con el `principalId` crudo que las asignaciones eran correctas — no fue un error real, solo una particularidad de cómo Azure AD resuelve el nombre para visualizarlo.

## Qué aprendimos (resumen)

1. Bicep calcula nombres y alcances de las asignaciones de rol **antes** de desplegar — si dependen de un output de otro módulo, hay que convertirlos en una referencia determinística (`existing` con el nombre armado a mano).
2. Una llave importada a Key Vault con `exportable: false` queda completamente usable para operaciones criptográficas (como `unwrapKey`, que probaremos en la Fase 4) — la privada nunca vuelve a salir en claro, ni siquiera para el administrador.
3. Los *local users* de SFTP sobre Blob son un sistema de permisos aparte de RBAC — viven a nivel del storage account, no de Azure AD.
4. `allowSharedKeyAccess: false` no es solo una propiedad decorativa: obliga a cambiar cómo te autenticas con el CLI (`--auth-mode login` en vez de una clave), igual que tendría que hacerlo ADF en producción.
5. `az bicep build` (sin desplegar nada) y `az deployment group what-if` (sin modificar nada) permiten atrapar errores de sintaxis y de dependencias antes de gastar un centavo o tocar un recurso real.
