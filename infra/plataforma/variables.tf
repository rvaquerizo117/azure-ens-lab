variable "grupo" {
  description = "Grupo de recursos creado por bootstrap."
  type        = string
}

variable "imagen" {
  description = "Imagen por su huella (sha256), para desplegar exactamente la que se ha probado."
  type        = string
  validation {
    condition     = can(regex("@sha256:[0-9a-f]{64}$", var.imagen))
    error_message = "La imagen debe ir fijada con @sha256:…, no con una etiqueta."
  }
}

variable "correo_avisos" {
  description = "Correo que recibe el aviso de que falta una carga."
  type        = string
  sensitive   = true
}

variable "horario" {
  description = "Hora de la carga, en UTC. La fuente publica cada día hacia las 19:30 UTC."
  type        = string
  default     = "0 4 * * *"
}

variable "max_paginas" {
  type    = number
  default = 30
}

variable "horas_maximas" {
  description = "Horas sin una carga completa que disparan el aviso."
  type        = number
  default     = 26
  validation {
    condition     = var.horas_maximas > 24 && var.horas_maximas < 48
    error_message = "Entre 25 y 47: la carga es diaria y la alerta mira dos días como máximo."
  }
}

variable "dias_bruto" {
  description = "Días que se conservan los expedientes de «bruto». Después, Azure guarda lo borrado 7 días más."
  type        = number
  default     = 21
}
