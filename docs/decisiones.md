# Decisiones

Cada una dice qué se eligió, por qué y qué se pierde.

## Archivos y DuckDB en lugar de una base de datos

Los datos son unas miles de filas que cambian una vez al día. DuckDB los procesa dentro de la propia tarea y el resultado se guarda en archivos. Así no hay un servidor encendido que pagar, actualizar y proteger. A cambio, no admite muchas escrituras a la vez y cada carga rehace todo; con años de datos habría que procesar solo lo nuevo.

## Container Apps en lugar de App Service o Kubernetes

La carga es una tarea programada y el panel recibe pocas visitas. Container Apps cobra por uso y baja a cero, y ejecuta la misma imagen que en local. A cambio, la primera visita tras un rato espera unos segundos.

## GitHub Container Registry en lugar de Azure Container Registry

El código es público y la imagen no contiene secretos, así que un registro privado solo añadiría coste. La imagen se despliega por su huella, de modo que nadie puede cambiarla por otra con el mismo nombre.

## Dos bloques de Terraform

`bootstrap` contiene lo que debe sobrevivir: estado, presupuestos, identidades y datos. Lo aplica el propietario, a mano. `plataforma` la despliega GitHub, y se crea y se destruye entera. Así, destruir el laboratorio no borra el aviso de gasto ni los permisos para volver a crearlo.

## Dos cuentas para los datos, fuera del despliegue

Los expedientes están en una cuenta de Storage privada, y lo que enseña la web, en otra. La red, las claves y el acceso anónimo se configuran por cuenta: con una sola, no se podría cerrar la red de los expedientes sin cerrar también la de la web. Hoy las dos coinciden en eso: aceptan conexiones desde internet y tienen desactivados las claves y el acceso anónimo. La privada tiene además el borrado automático de `bruto`.

Las crea el propietario desde `bootstrap`, en un grupo de recursos donde GitHub no tiene permisos. Quien controle el despliegue no puede activar las claves de esas cuentas ni borrarlas. Sí puede cambiar el programa de descarga y usar sus permisos. Ese programa escribe los expedientes en `bruto`, pero no puede leerlos. Quien lo cambie podría sobrescribirlos y ver lo que se descargue desde entonces. También podría reconstruirlos a partir de `limpio`: contiene las mismas licitaciones, y el nombre y el DNI inventados se calculan con su identificador y código público.

La carga y el panel usan dos roles propios: uno lee archivos y el otro los crea y los sobrescribe. El rol de Microsoft que escribe también borra archivos y contenedores. Con los propios, la carga no puede borrar, pero sí sobrescribir un archivo. Azure conserva 7 días el contenido sobrescrito, porque estas cuentas tienen [eliminación temporal](https://learn.microsoft.com/en-us/azure/storage/blobs/soft-delete-blob-overview) y no usan el espacio de nombres jerárquico. Para recuperarlo, el propietario tiene que asignarse antes un rol de datos sobre la cuenta. Hay una excepción: si un archivo ya se había borrado, crear otro con el mismo nombre y de otro tipo de blob elimina la copia recuperable.

El borrado automático de `bruto` incluye las copias instantáneas, porque Azure [no borra un archivo mientras tenga alguna](https://learn.microsoft.com/en-us/azure/storage/blobs/lifecycle-management-policy-structure) y a la carga le basta su permiso de escribir para crearlas. Quien controle la carga todavía puede evitarlo:

- **Con copias nuevas.** Alargan el plazo mientras siga dentro. Cuando pierda el acceso, la última se borra a los 21 días y después se borra el archivo.
- **Con un bloqueo sin vencimiento.** La regla [no puede borrar un archivo bloqueado](https://learn.microsoft.com/en-us/azure/storage/blobs/lifecycle-management-policy-monitor), y el bloqueo sigue aunque quien lo puso pierda el acceso.
- **Con blobs de páginas.** Azure no los borra con estas reglas.

En los dos últimos casos, el propietario tendría que asignarse un rol de datos y quitar el bloqueo o borrar el archivo a mano.

A cambio, destruir la plataforma deja los datos, y borrarlos necesita [otra orden](desplegar.md#borrar-los-datos). Tampoco avisa nadie si alguien cambia las cuentas a mano: se ve al volver a ejecutar `terraform plan` en `bootstrap`.

## Tres capas con distinto dueño

| Capa | Cuenta | Contiene | Carga | Panel |
|---|---|---|---|---|
| `bruto` | Privada | Los expedientes, con nombre y DNI inventados donde el ganador puede ser una persona. Es lo que intenta leer el ataque 1. Se borra a los 21 días y Azure guarda lo borrado 7 más | Escribe | Sin acceso |
| `limpio` | Privada | Solo los campos necesarios, sin contactos. El título y el organismo pasan por un filtro de datos personales | Lee y escribe | Sin acceso |
| `listo` | Publicada | Lo que se publica | Lee y escribe | Lee |

Si alguien tomara el control del panel, solo vería lo que ya es público.

## Personas inventadas en lugar de reales

La fuente publica el nombre y el DNI de los autónomos que ganan un contrato, y contactos de los organismos. El laboratorio necesita un dato que proteger, pero no que sea de alguien. Por eso el archivo original no se guarda en ningún sitio: se lee en memoria y a `bruto` solo pasan los campos necesarios. Donde el ganador puede ser una persona, [extraer.py](../app/plataforma/extraer.py) pone un nombre y un DNI inventados.

- **La prueba es la misma.** Azure permite o rechaza una lectura sin mirar qué contiene el archivo.
- **El DNI no vale.** Sale del identificador de la licitación, no de la persona, y lleva a propósito una letra que no le corresponde.
- **No se usan alias.** Un código o un hash del DNI sigue siendo un dato personal, porque permite volver a la persona.

A cambio, no se puede repetir una carga antigua desde `bruto`: hay que volver a descargarla. Tampoco equivale a anonimizar: el enlace de cada licitación lleva a la fuente, que sí publica al ganador.

## Un filtro de datos personales con reglas fijas

El título de una licitación lo escribe cada organismo y podría incluir un DNI, un teléfono o un nombre. Que la fuente ya lo publique no justifica volver a difundirlo. Por eso, antes de guardar el título y el nombre del organismo, [privacidad.py](../app/plataforma/privacidad.py) sustituye por «[dato retirado]»:

- los DNI y NIE cuya letra corresponde al número;
- los correos y los teléfonos españoles;
- en el título, el nombre del ganador si su NIF no es claramente de una entidad, porque podría ser una persona.

Antes de publicar, una prueba busca otra vez DNI y NIE, que son los datos más delicados. Si encuentra uno, no se publica nada. El número de expediente no se guarda, porque la web no lo usa y a veces tiene la misma forma que un DNI.

Se eligieron reglas fijas porque el mismo texto da siempre el mismo resultado y cada regla se puede probar. Un modelo que reconozca nombres encontraría más, pero también se equivocaría, y añadiría una dependencia grande. Sustituir el DNI por un hash no sirve: hay tan pocos números posibles que se pueden probar todos.

A cambio, el filtro no reconoce el nombre de alguien que no sea el ganador. Reduce el riesgo, pero no equivale a anonimizar los datos. Ese nombre podría quedar en los tres contenedores.

## Un hueco es un error

La fuente parte los datos en páginas enlazadas. Si la carga no llega a enlazar con la anterior, faltan licitaciones. En ese caso publica lo que tiene, pero termina con error y no da el día por cargado, así que la siguiente vuelve a intentarlo.

## La alerta vigila la ausencia

Avisa si no hay una carga completa en 26 horas. Una alerta sobre errores no diría nada si la tarea ni siquiera llegara a empezar.

La consulta cuenta las cargas y devuelve una fila solo si no hay ninguna. Si contara Azure Monitor, lo haría por los tramos de 24 horas de la regla, y se mezclarían dos plazos.

## El plan no se publica como artefacto

En un repositorio público, cualquiera con cuenta de GitHub puede descargar los artefactos. El archivo del plan se guarda en Azure, donde se borra a los siete días, aproximadamente, y se puede recuperar durante unos 30 más. Por GitHub solo pasa su huella. El nombre es el mismo en todos los intentos de una ejecución, para poder reintentar solo la aplicación con el plan aprobado. El resumen que se lee para aprobar sí aparece en los registros, que son públicos.
