# Azure ENS Lab

Laboratorio de plataforma y seguridad en Azure. Despliega una aplicación con Terraform y GitHub Actions, sin guardar en GitHub ninguna clave de Azure, y pondrá a prueba tres protecciones: permisos mínimos, Azure Policy y alertas.

**Hoy está hecha la aplicación:** descarga los contratos de tecnología de la Plataforma de Contratación del Sector Público y los muestra en una web. Funciona en local y está preparada para Azure, donde todavía no se ha desplegado.

Las protecciones se corresponden con unas pocas medidas del Esquema Nacional de Seguridad (ENS). El laboratorio no cumple el ENS ni lo pretende.

## Estado

| Versión | Qué demuestra | Estado |
|---|---|---|
| `v0.1.0` | La aplicación, desplegada en Azure y probada punto por punto | Funciona en local. **Sin desplegar en Azure** |
| `v0.2.0` | Una regla de Azure Policy que la cuenta propietaria no puede quitar, y una alerta cuando alguien se da permiso | Pendiente |
| `v0.3.0` | Seis ataques, sin las protecciones y con ellas | Pendiente |
| `v1.0.0` | Todo medido, y el laboratorio destruido y vuelto a crear | Pendiente |

## Cómo funciona

Así quedará en Azure. En local es igual, salvo que la carga se lanza a mano, no hay avisos y los datos no caducan.

```mermaid
flowchart LR
  F[Plataforma de Contratación] -->|Atom, una vez al día| C[Tarea de carga]
  C -->|personas inventadas, unos 28 días| B[(bruto)]
  C -->|filtro de datos personales| L[(limpio)]
  L --> D[dbt + DuckDB<br>con pruebas] -->|solo si pasan| P[(listo)]
  P -->|solo lectura| W[Panel]
  C -.->|registros| M[Log Analytics] -.->|si falta una carga| A[Correo]
```

## Pruébalo

Necesitas Docker con Compose. Ni cuenta de Azure ni claves.

```bash
docker compose up -d --wait panel
docker compose run --rm carga
```

Abre <http://127.0.0.1:8090>. La carga descarga unos 30 MB y tarda unos dos minutos, porque la fuente es lenta. El panel tarda hasta un minuto en mostrar los datos nuevos.

Para quitar los contenedores y los datos: `docker compose --profile tareas down -v`. En local los datos no caducan. Los ajustes están en [.env.example](.env.example).

## Qué merece la pena mirar

- **GitHub no guarda ninguna clave de Azure.** Entra con identidad federada. [infra/bootstrap](infra/bootstrap/main.tf)
- **Los expedientes y lo publicado están en cuentas distintas.** Ninguna admite claves compartidas, y la identidad que despliega no tiene permisos sobre ellas. [almacen.tf](infra/bootstrap/almacen.tf)
- **La identidad que despliega no puede dar permisos.** Los crea el propietario, a mano. Esa identidad sí puede cambiar el programa de descarga. Con él no puede leer los expedientes guardados, pero sí ver los que descarga y reconstruir los anteriores, como explica [decisiones.md](docs/decisiones.md#dos-cuentas-para-los-datos-fuera-del-despliegue). [infra/bootstrap](infra/bootstrap/main.tf)
- **Se aplica el plan que se aprobó.** Antes se comprueba que su hash es el mismo. [desplegar.yml](.github/workflows/desplegar.yml). La aprobación se activa una vez en GitHub, en el [paso 3 de la guía](docs/desplegar.md).
- **Datos personales.** La fuente publica el DNI de los autónomos. Un adjudicatario solo se muestra si su NIF es de una entidad, y un filtro de reglas fijas retira de los títulos los DNI, correos y teléfonos. [extraer.py](app/plataforma/extraer.py), [privacidad.py](app/plataforma/privacidad.py)
- **Los fallos se ven.** Una descarga incompleta cuenta como fallo, y la alerta vigila que la carga ocurra, no solo que falle. [carga.py](app/plataforma/carga.py), [avisos.tf](infra/plataforma/avisos.tf)

Todas las piezas, en local, en Azure y en GitHub, están en [docs/infraestructura.md](docs/infraestructura.md). El porqué de las decisiones principales está en [docs/decisiones.md](docs/decisiones.md), y los pasos para Azure, en [docs/desplegar.md](docs/desplegar.md).

## Comprobaciones

```bash
./comprobar.sh
```

Ejecuta las mismas comprobaciones que GitHub, salvo la rama, el título y el issue del pull request: pruebas, vulnerabilidades en dependencias, arranque real, Terraform contra un Azure simulado y análisis de seguridad. Lo que se ha dejado pasar, con su motivo, está en [.checkov.yml](.checkov.yml) y [.gitleaks.toml](.gitleaks.toml).

## Límites conocidos

- El Terraform se ha validado y probado con un proveedor simulado, no contra Azure.
- Solo se leen las licitaciones publicadas directamente en la Plataforma, no las de las plataformas autonómicas. La fuente tampoco incluye los contratos menores.
- Solo entran las licitaciones con código de contrato (CPV) de informática. La ciberseguridad se marca por palabras del título, así que habrá algunas sin marcar o mal marcadas.
- El título lo escribe cada organismo. El filtro retira DNI, NIE, correos, teléfonos y el nombre del ganador si puede ser una persona, pero no reconoce cualquier otro nombre. [Por qué se hace así](docs/decisiones.md#un-filtro-de-datos-personales-con-reglas-fijas).

## Datos y autoría

Datos: Plataforma de Contratación del Sector Público, Ministerio de Hacienda, filtrados y resumidos.

Autor: [Rubén Vaquerizo Sánchez](https://www.linkedin.com/in/rub%C3%A9n-vaquerizo-s%C3%A1nchez-478b5344/)
