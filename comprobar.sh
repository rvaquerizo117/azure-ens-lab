#!/usr/bin/env bash
# Las mismas comprobaciones en local y en GitHub. Solo necesita Docker.
# Uso: ./comprobar.sh [app|arranque|infra|seguridad]   (sin nada, todas)
#      ./comprobar.sh carga   (aparte: descarga datos de la fuente, que es lenta y no depende de nosotros)
set -euo pipefail
cd "$(dirname "$0")"

TERRAFORM=hashicorp/terraform:1.17.3@sha256:6d6999dfef9c3b8c2e2b34bd13cd8c5f856b17565933d505c62add4893891a0f
ACTIONLINT=rhysd/actionlint:1.7.12@sha256:b1934ee5f1c509618f2508e6eb47ee0d3520686341fec936f3b79331f9315667
CHECKOV=bridgecrew/checkov:3.4.16@sha256:6188757e379c3e9874afb7ad9c33be7a7035c9cee8a98018b5350c26721fa296
GITLEAKS=zricethezav/gitleaks:v8.30.1@sha256:c00b6bd0aeb3071cbcb79009cb16a60dd9e0a7c60e2be9ab65d25e6bc8abbb7f

# Construye la imagen de pruebas y pasa el estilo, las pruebas y la búsqueda de dependencias vulnerables.
app() {
  docker build -q --target pruebas -t azure-ens-lab:pruebas app
  docker run --rm azure-ens-lab:pruebas sh -c \
    'ruff check . && ruff format --check . && pytest -q && pip-audit --require-hashes --disable-pip -r requirements.txt'
}

# Un proyecto aparte, para no tocar los datos de tu copia local.
dc() { docker compose -p azure-ens-lab-prueba --profile tareas "$@"; }

# Levanta todo y comprueba la web sin datos y el almacén.
arranque() (
  export PUERTO_PANEL="${PUERTO_PRUEBA:-8091}"
  trap 'dc down -v --remove-orphans >/dev/null 2>&1' EXIT
  dc build -q
  dc up -d --wait almacen panel
  curl -fsS "http://127.0.0.1:$PUERTO_PANEL/" | grep -q 'Falta la primera carga'
  echo "panel: responde y dice que no hay datos"
  if dc run --rm -T carga comprobar; then echo "debía avisar de que falta una carga"; exit 1; fi
  dc run --rm -T --entrypoint python carga -c \
    'from plataforma import almacen as a; a.preparar_local(); a.escribir("listo","x",b"ok"); assert a.leer("listo","x")==b"ok"; assert a.listar("listo")==["x"]; print("almacén: escribe, lee y lista")'
)

# Hace una carga real y comprueba que en «bruto» no queda ningún DNI que pueda ser de alguien. Lo borra todo al acabar.
carga() (
  trap 'dc down -v --remove-orphans >/dev/null 2>&1' EXIT
  dc build -q
  dc run --rm -T carga
  dc run --rm -T --entrypoint python carga -c '
import gzip, re
from plataforma import almacen as a
from plataforma.extraer import LETRAS_DNI

archivos = a.listar(a.BRUTO)
texto = "".join(gzip.decompress(a.leer(a.BRUTO, n)).decode() for n in archivos)
numeros = re.findall(r"\b([XYZ]?\d{7,8})([A-Z])\b", texto)
validos = [n for n, letra in numeros if LETRAS_DNI[int(n.translate(str.maketrans("XYZ", "012"))) % 23] == letra]
ficticias = texto.count("Persona Ficticia")
print(f"bruto: {len(archivos)} archivos, {ficticias} personas ficticias, {len(validos)} DNI o NIE con letra válida")
assert archivos and ficticias and not validos
'
)

# Falla si un permiso o un rol propio de Terraform no está en su prueba: el Azure simulado no avisa de lo que nadie le pregunta.
permisos() {
  local tipo prueba texto nombre mal=0
  if grep -rnE --include='*.tf*' --exclude-dir=.terraform 'role_(assignment|definition)' infra/plataforma; then
    echo "la plataforma no puede dar permisos: se dan en infra/bootstrap"; mal=1
  fi
  while read -r tipo prueba; do
    texto=$(sed -n "/^run \"$prueba\"/,/^}/p" infra/bootstrap/tests/datos.tftest.hcl)
    for nombre in $(grep -rhoE --include='*.tf' --exclude-dir=.terraform "^resource \"[a-z_]*$tipo\" \"[^\"]+\"" infra/bootstrap | tr -d '"' | awk '{print $2 "." $3}'); do
      grep -qE "\b$nombre\b" <<<"$texto" || { echo "$nombre no está en la prueba $prueba"; mal=1; }
    done
  done <<<$'role_assignment lista_completa_de_permisos\nrole_definition acciones_de_los_roles_propios'
  return $mal
}

# Revisa los permisos y el formato de Terraform, y ejecuta sus pruebas contra un Azure simulado.
infra() {
  permisos
  tf() { docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp -v "$PWD/infra:/infra" "$TERRAFORM" "$@"; }
  tf fmt -check -recursive /infra
  for modulo in bootstrap plataforma; do
    tf -chdir=/infra/$modulo init -backend=false -input=false -lockfile=readonly >/dev/null
    tf -chdir=/infra/$modulo validate
    tf -chdir=/infra/$modulo test
  done
}

# Busca errores en los flujos, claves en el historial y malas configuraciones.
seguridad() {
  docker run --rm -v "$PWD:/repo:ro" -w /repo "$ACTIONLINT" -color
  if grep -n 'run_attempt' .github/workflows/desplegar.yml; then
    echo "el nombre del plan no puede cambiar en cada intento: «aplicar» no lo encontraría"; exit 1
  fi
  docker run --rm -v "$PWD:/repo:ro" "$GITLEAKS" git /repo --no-banner --redact
  docker run --rm -v "$PWD:/repo:ro" "$CHECKOV" -d /repo --config-file /repo/.checkov.yml
}

for paso in "${@:-app arranque infra seguridad}"; do
  for p in $paso; do echo "== $p"; "$p"; done
done
