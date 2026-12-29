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

Nada de este apartado está desplegado todavía: es lo que creará Terraform. Todo va en la región West Europe. Son dos grupos de recursos para poder destruir la plataforma sin perder el estado de Terraform, los avisos de gasto ni las identidades que permiten volver a crearla.

```mermaid
flowchart LR
  F[Plataforma de Contratación] --> J
  subgraph P[rg-licitaciones: su contenido se puede destruir]
    J[job-carga] --> S[(Storage Account<br>bruto, limpio, listo)]
    S --> W[app-panel]
    J -.registros.-> L[Log Analytics] -.-> A[Alerta]
  end
  W --> V[Visitantes, por HTTPS]
  A -.-> C[Correo]
  subgraph B[rg-licitaciones-base: permanece]
    E[(Storage Account<br>estado de Terraform y planes)]
    I[Identidades de GitHub]
  end
  I -->|despliegan| P
```

### `rg-licitaciones`: la plataforma

La despliega GitHub Actions desde [infra/plataforma/](../infra/plataforma). Se pueden destruir todos sus recursos, incluidos los datos descargados; el grupo vacío permanece.

| Recurso | Para qué sirve | Archivo |
|---|---|---|
| Entorno de Container Apps `cae-licitaciones` | Ejecuta los dos programas | [app.tf](../infra/plataforma/app.tf) |
| Container Apps Job `job-carga` | Descarga las licitaciones cada día a las 04:00 UTC | [app.tf](../infra/plataforma/app.tf) |
| Container App `app-panel` | La web pública, solo por HTTPS. Sin visitas se apaga y no cuesta | [app.tf](../infra/plataforma/app.tf) |
| Storage Account `stlicita…` | Guarda los datos en tres contenedores: `bruto`, los expedientes, con [personas inventadas](decisiones.md#personas-inventadas-en-lugar-de-reales); `limpio`, solo los campos necesarios, tras pasar por un [filtro de datos personales](decisiones.md#un-filtro-de-datos-personales-con-reglas-fijas); y `listo`, lo que publica la web. Los dos últimos no caducan | [almacen.tf](../infra/plataforma/almacen.tf) |
| Regla de borrado | Borra lo que hay en `bruto` a los 21 días. Se puede recuperar 7 más | [almacen.tf](../infra/plataforma/almacen.tf) |
| Dos identidades administradas, `id-licitaciones-carga` e `id-licitaciones-panel` | Una para cada programa | [main.tf](../infra/plataforma/main.tf) |
| Log Analytics `log-licitaciones` | Guarda 30 días los mensajes de los programas, con un tope diario de 0,15 GB | [avisos.tf](../infra/plataforma/avisos.tf) |
| Grupo de acciones `ag-licitaciones` | A quién avisa la alerta | [avisos.tf](../infra/plataforma/avisos.tf) |
| Alerta `alerta-falta-carga` | Envía un correo si no hay una descarga completa en 26 horas | [avisos.tf](../infra/plataforma/avisos.tf) |

### `rg-licitaciones-base`: lo que permanece

Se crea una vez, a mano, desde [infra/bootstrap/](../infra/bootstrap). Existe antes que la plataforma y no se borra con ella.

| Recurso | Para qué sirve |
|---|---|
| Storage Account `sttfestado…` | Guarda el estado de Terraform y los planes que se aprueban antes de cada despliegue. Los planes se borran a los 7 días y se pueden recuperar 30 más |
| Dos identidades administradas, `id-github-plan` e `id-github-aplicar` | GitHub entra en Azure con ellas, sin guardar ninguna clave |
| Dos presupuestos de 5 € al mes, `presupuesto-base` y `presupuesto-plataforma` | Uno por grupo de recursos. Envían un correo, pero no detienen nada |

El grupo `rg-licitaciones` y su presupuesto también se crean aquí, así que permanecen aunque se destruya la plataforma.

### Quién puede hacer qué

| Identidad | Permiso |
|---|---|
| `carga` | Leer y escribir en `bruto`, `limpio` y `listo` |
| `panel` | Leer `listo` |
| GitHub, `plan` | Leer la plataforma y el estado, consultar las claves de los servicios, que Terraform necesita para comparar, y guardar el plan. Las del Storage Account están desactivadas; la de Log Analytics sí sirve para enviarle registros. Esas consultas están en un rol propio, `Comparador de Terraform (licitaciones)` |
| GitHub, `aplicar` | Cambiar los recursos de `rg-licitaciones` y asignar o quitar solo dos roles, de lectura y de escritura de datos. Exige que una persona lo apruebe en GitHub |

Con ese permiso, `aplicar` no puede hacerse propietaria, pero sí podría darse acceso a los datos, incluido `bruto`. Lo que lo frena es la aprobación de cada despliegue. El propietario de la suscripción también puede darse cualquier permiso.

Los dos Storage Account tienen desactivadas las claves compartidas y el acceso anónimo.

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
