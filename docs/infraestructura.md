# Infraestructura

Qué piezas tiene la plataforma, para qué sirve cada una y en qué archivo se define. La plataforma es un programa que descarga licitaciones públicas y una web que las muestra. En el código, el programa de descarga se llama `carga` y la web, `panel`.

| Entorno | Se define en | Estado |
|---|---|---|
| Local | [compose.yaml](../compose.yaml) | Funciona |
| Azure | [infra/](../infra), con Terraform | Escrita y probada con un Azure simulado. Sin desplegar |
| GitHub | [.github/workflows/](../.github/workflows) | Flujos escritos. Sin ejecutar todavía contra Azure |

Los dos programas van en una sola imagen de contenedor, que es la misma en local y en Azure.

## En local

<!-- dibujo: local -->

Tres contenedores de Docker Compose:

| Contenedor | Qué hace | Red | Memoria máxima |
|---|---|---|---|
| `almacen` | Guarda los archivos. Es Azurite, el emulador de Azure Storage de Microsoft | Solo la interna, sin salida a internet | 512 MB |
| `panel` | La web, en `http://127.0.0.1:8090`. Por defecto solo se abre desde el propio equipo; con `DIRECCION_PANEL`, también desde la red local | Interna y salida | 256 MB |
| `carga` | Descarga las licitaciones. Se lanza a mano y termina sola | Interna y salida | 1 GB |

Los datos quedan en el volumen `datos` hasta que se borra. El puerto y otros ajustes se cambian como indica [.env.example](../.env.example).

## En Azure

Nada de este apartado está desplegado todavía: es lo que creará Terraform. Todo va en la región West Europe, en tres grupos de recursos:

- La plataforma tiene el suyo para poder destruirla sin perder el resto.
- Los datos tienen otro porque GitHub, que despliega la plataforma, no debe tener ningún rol donde se guardan.
- El tercero conserva lo que permite volver a crear la plataforma: el estado de Terraform y las identidades.

```mermaid
flowchart LR
  F[Plataforma de Contratación] --> J
  subgraph P[rg-licitaciones: su contenido se puede destruir]
    J[job-carga]
    W[app-panel]
    J -.registros.-> L[Log Analytics] -.-> A[Alerta]
  end
  subgraph D[rg-licitaciones-datos: permanece]
    S1[(Cuenta privada<br>bruto, limpio)]
    S2[(Cuenta publicada<br>listo)]
  end
  J --> S1
  J --> S2
  S2 --> W
  W --> V[Visitantes, por HTTPS]
  A -.-> C[Correo]
  subgraph B[rg-licitaciones-base: permanece]
    E[(Storage Account<br>estado de Terraform y planes)]
    I[Identidades de GitHub]
    K[Identidades de los programas]
  end
  I -->|despliegan| P
  K -.->|las usan los programas| P
```

### `rg-licitaciones`: la plataforma

La despliega GitHub Actions desde [infra/plataforma/](../infra/plataforma). Se pueden destruir todos sus recursos. El grupo vacío y los datos descargados permanecen.

| Recurso | Para qué sirve | Archivo |
|---|---|---|
| Entorno de Container Apps `cae-licitaciones` | Ejecuta los dos programas | [app.tf](../infra/plataforma/app.tf) |
| Container Apps Job `job-carga` | Descarga las licitaciones cada día a las 04:00 UTC | [app.tf](../infra/plataforma/app.tf) |
| Container App `app-panel` | La web pública, solo por HTTPS. Sin visitas se apaga y no cuesta | [app.tf](../infra/plataforma/app.tf) |
| Log Analytics `log-licitaciones` | Guarda 30 días los mensajes de los programas, con un tope diario de 0,15 GB | [avisos.tf](../infra/plataforma/avisos.tf) |
| Grupo de acciones `ag-licitaciones` | A quién avisa la alerta | [avisos.tf](../infra/plataforma/avisos.tf) |
| Alerta `alerta-falta-carga` | Envía un correo si no hay una descarga completa en 26 horas | [avisos.tf](../infra/plataforma/avisos.tf) |

### `rg-licitaciones-datos`: los datos

Se crea a mano desde [infra/bootstrap/almacen.tf](../infra/bootstrap/almacen.tf). GitHub no tiene ningún rol en este grupo. Recibe las direcciones de las dos cuentas y las identidades de los programas; qué puede hacer con ellas está en [Quién puede hacer qué](#quién-puede-hacer-qué).

| Recurso | Para qué sirve |
|---|---|
| Storage Account `stlicitaprivada…` | Guarda dos contenedores: `bruto`, los expedientes, con [personas inventadas](decisiones.md#personas-inventadas-en-lugar-de-reales); y `limpio`, solo los campos necesarios, tras pasar por un [filtro de datos personales](decisiones.md#un-filtro-de-datos-personales-con-reglas-fijas). `limpio` no caduca |
| Storage Account `stlicitapublicada…` | Guarda `listo`, lo que publica la web. No caduca |
| Regla de borrado | Borra los archivos de `bruto` y sus copias instantáneas a los 21 días de crearse. Se pueden recuperar 7 más. Hay [formas de evitarlo](decisiones.md#dos-cuentas-para-los-datos-fuera-del-despliegue) |

### `rg-licitaciones-base`: lo que permanece

Se crea una vez, a mano, desde [infra/bootstrap/](../infra/bootstrap). Existe antes que la plataforma y no se borra con ella.

| Recurso | Para qué sirve |
|---|---|
| Storage Account `sttfestado…` | Guarda el estado de Terraform y los planes que se aprueban antes de cada despliegue. Los planes se borran a los 7 días y se pueden recuperar 30 más |
| Dos identidades administradas, `id-github-plan` e `id-github-aplicar` | GitHub entra en Azure con ellas, sin guardar ninguna clave |
| Dos identidades administradas, `id-licitaciones-carga` e `id-licitaciones-panel` | Una para cada programa. Están aquí, y no con la plataforma, para que el despliegue no pueda añadirles una credencial |
| Dos presupuestos de 5 € al mes, `presupuesto-base` y `presupuesto-plataforma` | Uno para este grupo y otro para la plataforma. Envían un correo, pero no detienen nada. El grupo de los datos no tiene |

El grupo `rg-licitaciones` y su presupuesto también se crean aquí, así que permanecen aunque se destruya la plataforma.

### Quién puede hacer qué

| Identidad | Permiso |
|---|---|
| `carga` | Crear y sobrescribir archivos en `bruto`, `limpio` y `listo`, y leer los de `limpio` y `listo`. No puede leer `bruto`, ni borrar archivos o contenedores |
| `panel` | Leer los archivos de `listo` |
| GitHub, `plan` | Leer la plataforma y el estado, consultar las claves de los servicios, que Terraform necesita para comparar, y guardar el plan. La clave de Log Analytics sirve también para enviarle registros. Esas consultas están en un rol propio, `Comparador de Terraform (licitaciones)` |
| GitHub, `aplicar` | Cambiar los recursos de `rg-licitaciones`, sin dar permisos. Leer el plan y actualizar el estado. También puede poner las identidades `carga` y `panel` en un programa, con el rol Managed Identity Operator. Exige que una persona lo apruebe en GitHub |

Los permisos de `carga` y `panel` salen de dos roles propios, definidos en [almacen.tf](../infra/bootstrap/almacen.tf): `Datos: leer archivos (licitaciones)` y `Datos: escribir archivos (licitaciones)`. Si `carga` sobrescribe un archivo, el contenido anterior se puede recuperar durante 7 días. El motivo de usar roles propios y los límites de esa recuperación están en [decisiones.md](decisiones.md#dos-cuentas-para-los-datos-fuera-del-despliegue).

`aplicar` no puede asignar roles: ni se da acceso a las dos cuentas ni se lo da a otra identidad. Sí puede cambiar el programa que usa la identidad `carga`: con él no puede leer `bruto`, pero sí reconstruirlo a partir de `limpio`, sobrescribir archivos y ver lo que se descargue desde entonces. Lo que lo frena es la aprobación de cada despliegue. El propietario de la suscripción puede darse cualquier permiso.

Los tres Storage Account tienen desactivadas las claves compartidas y el acceso anónimo.

## En GitHub

| Pieza | Para qué sirve |
|---|---|
| [comprobar.yml](../.github/workflows/comprobar.yml) | Ejecuta las comprobaciones de `comprobar.sh` en cada pull request, en cada cambio de `main` y antes de desplegar |
| [nombres.yml](../.github/workflows/nombres.yml) | Revisa la rama, el título y el issue de cada pull request |
| [desplegar.yml](../.github/workflows/desplegar.yml) | Construye la imagen, calcula el plan, espera la aprobación y crea o destruye la plataforma. Se lanza a mano |
| GitHub Container Registry | Guarda la imagen de contenedor que usa Azure |

## Lo que todavía no existe

- Todo lo de Azure, hasta el primer despliegue.
- La red privada, que no está en Terraform: a los Storage Account se llega desde internet, aunque exigen una identidad con permiso.
- Azure Policy, el registro de accesos a los datos y los ataques del laboratorio.

Los pasos para desplegar están en [desplegar.md](desplegar.md), y el motivo de cada elección, en [decisiones.md](decisiones.md).
