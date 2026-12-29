#!/usr/bin/env bash
# Azure CLI y Terraform en un contenedor, sin instalarlos. Solo necesita Docker.
# Uso: infra/consola.sh            abre una terminal en infra/bootstrap
#      infra/consola.sh <orden>    ejecuta solo esa orden
# La sesión de Azure queda en un volumen. Para borrarla: docker volume rm azure-ens-lab-sesion
set -euo pipefail
cd "$(dirname "$0")"

AZURE=mcr.microsoft.com/azure-cli:2.94.1@sha256:32a819682322c5479caff119b47bf5d74ee2c745f779220b719046560c37903a
TERRAFORM=hashicorp/terraform:1.17.3@sha256:6d6999dfef9c3b8c2e2b34bd13cd8c5f856b17565933d505c62add4893891a0f

docker build -q -t azure-ens-lab:consola - >/dev/null <<EOF
FROM $TERRAFORM AS terraform
FROM $AZURE
COPY --from=terraform /bin/terraform /usr/local/bin/terraform
EOF

terminal=(-i)
if [ -t 0 ] && [ -t 1 ]; then terminal=(-it); fi

# El contenedor escribe como root; al salir, los archivos vuelven a ser de quien lo lanza.
docker run --rm "${terminal[@]}" -v "$PWD:/infra" -v azure-ens-lab-sesion:/root/.azure -w /infra/bootstrap \
  azure-ens-lab:consola bash -c '"${@:2}"; fin=$?; chown -R "$1" /infra; exit $fin' _ "$(id -u):$(id -g)" "${@:-bash}"
