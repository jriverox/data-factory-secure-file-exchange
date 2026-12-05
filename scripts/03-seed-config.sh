#!/usr/bin/env bash
set -euo pipefail

STG="${1:-stpocdatapb3ke}"
TABLE="Config"
AUTH="--auth-mode login"

echo "Storage de datos destino: $STG, tabla: $TABLE"

az storage entity insert $AUTH --account-name "$STG" --table-name "$TABLE" --if-exists replace --entity \
  PartitionKey=CONN \
  RowKey=sftp-sas-cobranzas \
  tipo=sftp \
  host=stpocsftppb3ke.blob.core.windows.net \
  puerto=22 \
  usuario=stpocsftppb3ke.sascobranzas \
  secretoPassword=sftp-sas-cobranzas-password \
  -o none

az storage entity insert $AUTH --account-name "$STG" --table-name "$TABLE" --if-exists replace --entity \
  PartitionKey=CONN \
  RowKey=sftp-banco1 \
  tipo=sftp \
  host=stpocsftppb3ke.blob.core.windows.net \
  puerto=22 \
  usuario=stpocsftppb3ke.banco1 \
  secretoPassword=sftp-banco1-password \
  -o none

az storage entity insert $AUTH --account-name "$STG" --table-name "$TABLE" --if-exists replace --entity \
  PartitionKey=sas-cobranzas_banco1 \
  RowKey=ENV_DebitoAutomatico_Cobro_poc \
  sistema=sas-cobranzas \
  banco=banco1 \
  direccion=ENV \
  conexionOrigen=sftp-sas-cobranzas \
  rutaOrigen=salida \
  patronNombre='COBRO_*.txt' \
  extensionesPermitidas=.txt \
  'tamanoMaximoBytes@odata.type=Edm.Int64' \
  tamanoMaximoBytes=10485760 \
  'minutosSinModificar@odata.type=Edm.Int32' \
  minutosSinModificar=1 \
  'llegaCifrado@odata.type=Edm.Boolean' \
  llegaCifrado=true \
  contenidoEsperado=texto \
  'pasosCifrado=[{"orden":1,"accion":"descifrar","llave":"cifrado-compartido-dev"}]' \
  rutaEntrada=sas-cobranzas/banco1 \
  rutaListo=sas-cobranzas/banco1 \
  conexionDestino=sftp-banco1 \
  rutaDestino=entrada \
  'activo@odata.type=Edm.Boolean' \
  activo=true \
  -o none

az storage entity insert $AUTH --account-name "$STG" --table-name "$TABLE" --if-exists replace --entity \
  PartitionKey=sas-cobranzas_banco2 \
  RowKey=ENV_DebitoAutomatico_Cobro_poc \
  sistema=sas-cobranzas \
  banco=banco2 \
  direccion=ENV \
  conexionOrigen=sftp-sas-cobranzas \
  rutaOrigen=salida-banco2 \
  patronNombre='COBRO_*.txt' \
  extensionesPermitidas=.txt \
  'tamanoMaximoBytes@odata.type=Edm.Int64' \
  tamanoMaximoBytes=10485760 \
  'minutosSinModificar@odata.type=Edm.Int32' \
  minutosSinModificar=1 \
  'llegaCifrado@odata.type=Edm.Boolean' \
  llegaCifrado=true \
  contenidoEsperado="" \
  pasosCifrado='[]' \
  rutaEntrada=sas-cobranzas/banco2 \
  rutaListo=sas-cobranzas/banco2 \
  conexionDestino=sftp-banco1 \
  rutaDestino=entrada-banco2 \
  'activo@odata.type=Edm.Boolean' \
  activo=true \
  -o none

echo "Tabla Config cargada. Filas:"
az storage entity query $AUTH --account-name "$STG" --table-name "$TABLE" --select PartitionKey RowKey -o table
