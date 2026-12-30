variable "suscripcion" {
  description = "Identificador de la suscripción de Azure."
  type        = string
}

variable "repositorio" {
  description = "Repositorio de GitHub que puede desplegar, como usuario/repositorio."
  type        = string
  validation {
    condition     = can(regex("^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$", var.repositorio))
    error_message = "Debe tener la forma usuario/repositorio, sin comodines."
  }
}

# GitHub incluye estos dos números en la identidad de los repositorios creados desde el 15/07/2026.
# No se reutilizan: si alguien crea otro repositorio con el mismo nombre, Azure no lo acepta.
variable "propietario_id" {
  description = "Número que identifica en GitHub al dueño del repositorio."
  type        = string
  validation {
    condition     = can(regex("^[0-9]+$", var.propietario_id))
    error_message = "Debe ser el número, no el nombre."
  }
}

variable "repositorio_id" {
  description = "Número que identifica el repositorio en GitHub."
  type        = string
  validation {
    condition     = can(regex("^[0-9]+$", var.repositorio_id))
    error_message = "Debe ser el número, no el nombre."
  }
}

variable "correo_avisos" {
  description = "Correo que recibe los avisos de gasto."
  type        = string
  sensitive   = true
}

variable "presupuesto_desde" {
  description = "Primer día del mes en curso, como 2027-01-01T00:00:00Z."
  type        = string
  validation {
    condition     = can(regex("^\\d{4}-\\d{2}-01T00:00:00Z$", var.presupuesto_desde))
    error_message = "Azure exige el día 1 del mes, con la forma 2027-01-01T00:00:00Z."
  }
}

variable "presupuesto_mensual" {
  description = "Gasto mensual que dispara los avisos, por grupo de recursos y en la moneda de la suscripción."
  type        = number
  default     = 5
}

variable "nombre" {
  type    = string
  default = "licitaciones"
}

variable "region" {
  type    = string
  default = "westeurope"
}

variable "dias_bruto" {
  description = "Días que se conservan los expedientes de «bruto». Después, Azure guarda lo borrado 7 días más."
  type        = number
  default     = 21
}
