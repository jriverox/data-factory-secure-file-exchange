# Glosario

Términos de Azure (y de este proyecto) explicados en una línea, en el orden en que aparecieron.

- **Resource group (grupo de recursos):** contenedor lógico que agrupa recursos de Azure para administrarlos, facturarlos y borrarlos juntos; no tiene costo por sí mismo. Aquí: `rg-poc-bancos`.
- **Resource provider:** el servicio de Azure responsable de un tipo de recurso (ej. `Microsoft.DataFactory` crea y administra Data Factories); una suscripción debe tenerlo *registrado* antes de poder crear ese tipo de recurso en ella.
- **Budget (presupuesto):** una alarma de gasto sobre un alcance (suscripción o resource group) que dispara notificaciones por correo cuando el gasto *actual* supera ciertos umbrales porcentuales; no limita ni corta el gasto, solo avisa.
- **Integration Runtime (IR):** el motor de cómputo que usa Azure Data Factory para mover y transformar datos; puede ser *Azure IR* (manejado por Microsoft, sin VM propia), *Self-Hosted IR (SHIR)* (una VM que tú administras, usada cuando hay redes privadas) o *Managed VNet IR* (Azure IR pero inyectado en tu VNet).
