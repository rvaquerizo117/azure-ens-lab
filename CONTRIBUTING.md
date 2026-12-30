# Reglas para cambiar el código

## Siempre

- Ejecuta `./comprobar.sh` antes de dar algo por terminado.
- Cada error corregido lleva una prueba que falla sin la corrección.
- Fija versiones: imágenes por huella, acciones por commit y paquetes con hashes.
- Si un analizador avisa, corrígelo o anota el motivo en `.checkov.yml`.
- Si cambias un paso de instalación, actualiza el README en el mismo cambio. Si cambias una pieza de `infra/`, `compose.yaml` o `.github/`, actualiza `docs/infraestructura.md`.

## Nunca

- Claves, tokens o identificadores de la cuenta y la suscripción de Azure en el código, los registros o las pruebas.
- Datos reales en las pruebas: los de `app/tests` son inventados.
- Publicar un dato personal. Ante la duda, no se publica.
- Dar a la identidad de despliegue permisos fuera de su grupo de recursos, salvo el estado y los planes de Terraform, y poner en un programa las identidades de la carga y del panel.
- Ejecutar técnicas de ataque sin aprobación o fuera de este laboratorio.
