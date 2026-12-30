# Desplegar en Azure

> Estos pasos todavía no se han ejecutado contra una cuenta real.

La idea es que nadie cree nada a mano en el portal. Tú preparas una vez el terreno desde tu equipo y, a partir de ahí, GitHub crea la plataforma con Terraform. Antes de tocar Azure, te enseña lo que va a hacer y espera tu aprobación.

Queda un problema por resolver: GitHub necesita entrar en tu cuenta de Azure. Lo cómodo sería guardar allí una contraseña, pero una contraseña se puede filtrar. Aquí Azure se fía de un único repositorio y le da un permiso que caduca en cada ejecución. Por eso el orden importa: primero existe el repositorio, luego Azure aprende a reconocerlo y al final se despliega.

## Coste

Con la plataforma encendida y pocas visitas se esperan unos 0,5 € al mes: 0,46 € de la alerta y menos de 0,10 € de los tres Storage Account. La web se apaga sola cuando no hay visitas y los registros tienen un tope. Si las visitas la mantienen encendida todo el mes, son unos 20 €. Es una estimación con los precios de West Europe de diciembre de 2026.

El presupuesto avisa por correo cuando un grupo de recursos se acerca a 5 € y cuando llega. Hay uno para la plataforma y otro para el grupo base; el grupo de los datos no tiene. **No detiene nada:** para dejar de gastar hay que destruir la plataforma.

## Qué necesitas

- Docker, `jq` y [GitHub CLI](https://cli.github.com) con la sesión iniciada.
- Ser propietario de la suscripción de Azure.

Azure CLI y Terraform no se instalan: [infra/consola.sh](../infra/consola.sh) los ejecuta en un contenedor.

Las órdenes son para `bash`; si usas otra terminal, como fish, escribe antes `bash`. Lánzalas todas desde la carpeta del repositorio y en la misma terminal, porque estas dos variables se usan más abajo:

```bash
export REPO=usuario/azure-ens-lab
export CORREO=tu-correo@example.org
```

## 1. Crear el repositorio

```bash
gh repo create "$REPO" --public --source . --remote origin --push
```

La subida lanza las comprobaciones en la pestaña Actions. Espera a que terminen en verde.

## 2. Proteger la rama `main`

Lo que hay en `main` es lo que se despliega. Con esta regla, nadie sube cambios ahí directamente: entran por pull request y con las comprobaciones en verde. No pide la aprobación de otra persona, para poder trabajar en solitario.

La primera orden hace que cada pull request quede en un solo commit, con su título. La segunda crea la regla.

```bash
gh api -X PATCH "repos/$REPO" --silent \
  -F allow_squash_merge=true -F allow_merge_commit=false -F allow_rebase_merge=false \
  -f squash_merge_commit_title=PR_TITLE -f squash_merge_commit_message=PR_BODY

gh api -X POST "repos/$REPO/rulesets" --input - <<'EOF'
{
  "name": "main protegida",
  "target": "branch",
  "enforcement": "active",
  "conditions": { "ref_name": { "include": ["~DEFAULT_BRANCH"], "exclude": [] } },
  "rules": [
    { "type": "deletion" },
    { "type": "non_fast_forward" },
    { "type": "pull_request", "parameters": {
        "required_approving_review_count": 0,
        "dismiss_stale_reviews_on_push": false,
        "require_code_owner_review": false,
        "require_last_push_approval": false,
        "required_review_thread_resolution": false,
        "allowed_merge_methods": ["squash"] } },
    { "type": "required_status_checks", "parameters": {
        "strict_required_status_checks_policy": true,
        "required_status_checks": [
          { "context": "aplicacion" },
          { "context": "infraestructura" },
          { "context": "seguridad" },
          { "context": "nombres" } ] } }
  ]
}
EOF
```

## 3. Exigir tu aprobación antes de cada despliegue

El entorno `azure` es la puerta: el paso que cambia Azure se queda esperando ahí hasta que lo apruebas. **Si te saltas esta parte, el despliegue no esperará a nadie.**

```bash
gh api -X PUT "repos/$REPO/environments/azure" --input - <<EOF
{
  "prevent_self_review": false,
  "reviewers": [{ "type": "User", "id": $(gh api user --jq .id) }],
  "deployment_branch_policy": { "protected_branches": false, "custom_branch_policies": true }
}
EOF
gh api -X POST "repos/$REPO/environments/azure/deployment-branch-policies" -f name=main
```

## 4. Preparar Azure

Aquí se crea lo que tiene que existir antes que la plataforma: tres grupos de recursos, los presupuestos, un Storage Account donde Terraform apunta lo que ha creado y las dos identidades que usará GitHub. Una calcula los cambios y no puede aplicarlos. La otra los aplica, y únicamente después de tu aprobación.

También se crean aquí los dos Storage Account de los datos y las identidades de los dos programas. Así, GitHub despliega la plataforma sin tener ningún rol sobre las cuentas de datos.

1. Inicia sesión. La orden te da un código para escribir en el navegador:

   ```bash
   infra/consola.sh az login --use-device-code
   ```

2. Escribe la configuración. Incluye los números con los que GitHub identifica tu usuario y tu repositorio: si alguien creara otro con el mismo nombre, Azure no lo aceptaría. Git ignora este archivo.

   ```bash
   cat > infra/bootstrap/terraform.tfvars <<EOF
   suscripcion       = "$(infra/consola.sh az account show --query id --output tsv)"
   repositorio       = "$REPO"
   propietario_id    = "$(gh api "repos/$REPO" --jq .owner.id)"
   repositorio_id    = "$(gh api "repos/$REPO" --jq .id)"
   correo_avisos     = "$CORREO"
   presupuesto_desde = "$(date +%Y-%m-01T00:00:00Z)"
   EOF
   ```

3. Crea los recursos. Terraform enseña la lista y no hace nada hasta que escribes `yes`:

   ```bash
   infra/consola.sh terraform init
   infra/consola.sh terraform apply
   ```

   Si falla al crear los contenedores por falta de permisos, espera unos minutos y repite la última orden: un permiso nuevo puede tardar hasta diez en funcionar. En una suscripción recién creada, el presupuesto puede tardar hasta 48 horas en estar disponible.

4. Crea vacío el archivo donde Terraform apuntará lo que haya en la plataforma. Solo hace falta una vez y lo haces tú, porque la identidad que calcula el plan puede leer ese archivo, pero no escribirlo:

   ```bash
   CUENTA="$(infra/consola.sh terraform output -json secretos_de_github | jq -r .TF_CUENTA_ESTADO)"
   infra/consola.sh env TF_DATA_DIR=/tmp/plataforma terraform -chdir=/infra/plataforma init \
     -backend-config="storage_account_name=$CUENTA" -backend-config="use_oidc=false"
   ```

5. Guarda una copia de `infra/bootstrap/terraform.tfstate` en un sitio seguro. Es la memoria de Terraform sobre lo que acaba de crear, y solo está en tu equipo.

## 5. Pasar los datos a GitHub

GitHub ya puede entrar, pero no sabe a qué cuenta ir. La primera orden le pasa los identificadores de Azure y las direcciones de los datos sin mostrarlos en pantalla. No son contraseñas; van como secretos para que no aparezcan en los registros, que son públicos.

```bash
infra/consola.sh terraform output -json secretos_de_github \
  | jq -r 'to_entries[] | "\(.key)=\(.value)"' | gh secret set --repo "$REPO" -f -
gh secret set CORREO_AVISOS --repo "$REPO" --body "$CORREO"
```

Comprueba con `gh secret list --repo "$REPO"` que hay trece.

## 6. Crear la plataforma

1. Lanza el despliegue:

   ```bash
   gh workflow run desplegar.yml --repo "$REPO" -f accion=crear
   ```

2. Solo la primera vez, cuando termine el paso `imagen`, haz pública la imagen: en tu perfil de GitHub, Packages, `azure-ens-lab`, Package settings, Change visibility. Azure la descarga sin credenciales, y si es privada no podrá.
3. En Actions, abre la ejecución y lee el paso `plan`. Es la lista exacta de lo que se va a crear. Si te convence, pulsa Review deployments y aprueba. Si falla el paso `aplicar`, puedes reintentar solo ese paso con Re-run failed jobs: usa el mismo plan. Si Terraform responde que el plan ha caducado (`Saved plan is stale`), lanza un despliegue nuevo.
4. Espera al correo de aviso **antes** de descargar nada. La alerta salta cuando falta una descarga completa, y recién creada la plataforma todavía no hay ninguna: es la forma de probarla sin romper nada. Puede repetirse cada hora hasta el paso siguiente.
5. Lanza la primera descarga:

   ```bash
   infra/consola.sh az containerapp job start --name job-carga --resource-group rg-licitaciones
   ```

   Son hasta 30 páginas, a cerca de un minuto cada una. Con esta orden ves cómo va; ha terminado cuando pone `Succeeded`:

   ```bash
   infra/consola.sh az containerapp job execution list --name job-carga --resource-group rg-licitaciones --output table
   ```

6. Pide la dirección de la web y ábrela:

   ```bash
   infra/consola.sh az containerapp show --name app-panel --resource-group rg-licitaciones \
     --query properties.configuration.ingress.fqdn --output tsv
   ```

Para destruirla, repite el primer paso con `accion=destruir` y aprueba. Los datos descargados se quedan.

Si la vuelves a crear tras una parada larga, la descarga puede fallar con el mensaje «quedan páginas por cargar», y fallará cada día. Continúa desde la última completa y lee 30 páginas como máximo. Para arreglarlo, sube `max_paginas` en [variables.tf](../infra/plataforma/variables.tf) y despliega, o borra los datos y empieza desde cero.

## Borrar los datos

La orden borra las dos cuentas de datos y las crea vacías, con los mismos nombres, contenedores y permisos. No toca la cuenta donde Terraform guarda su estado.

**Da por perdido lo borrado.** Antes de escribir `yes`, lee la lista. Terraform debe reemplazar las dos cuentas `datos`, los tres contenedores `capa`, los cuatro permisos `datos` y la regla `caducidad`. Si aparece `azurerm_storage_account.estado`, responde `no`.

```bash
infra/consola.sh terraform apply \
  -replace='azurerm_storage_account.datos["privada"]' \
  -replace='azurerm_storage_account.datos["publicada"]'
```

Si la orden falla a medias, ejecuta `infra/consola.sh terraform apply`, sin `-replace`, para crear lo que falte. Si una cuenta no llegó a borrarse, conserva sus datos: repite entonces la orden completa.

Los permisos nuevos pueden tardar hasta diez minutos en funcionar. Después, lanza otra descarga como en el paso 6: empieza desde cero.

## Qué comprobar la primera vez

- La web abre por HTTPS y muestra datos tras la descarga.
- El correo de aviso llega.
- Una subida directa a `main` se rechaza.
- Un segundo despliegue también puede calcular el plan, ya con la plataforma creada.
- El coste aparece en el portal. Puede tardar hasta 72 horas.
- Al destruir, el grupo `rg-licitaciones` queda vacío.
