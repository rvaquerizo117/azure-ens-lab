variable "grupo" {
  description = "Grupo de recursos creado por bootstrap."
  type        = string
}

# Lo que crea bootstrap. Un secreto que falta en GitHub llega vacío: se rechaza aquí y no al arrancar.
variable "almacen_url_privada" {
  description = "Dirección de la cuenta con «bruto» y «limpio»."
  type        = string
  validation {
    condition     = startswith(var.almacen_url_privada, "https://")
    error_message = "Debe empezar por https://."
  }
}

variable "almacen_url_publicada" {
  description = "Dirección de la cuenta con «listo»."
  type        = string
  validation {
    condition     = startswith(var.almacen_url_publicada, "https://")
    error_message = "Debe empezar por https://."
  }
}

variable "id_carga" {
  description = "Identidad de la carga, como recurso de Azure."
  type        = string
  validation {
    condition     = startswith(var.id_carga, "/subscriptions/")
    error_message = "Debe empezar por /subscriptions/."
  }
}

variable "client_id_carga" {
  description = "Identificador con el que la carga pide acceso a los datos."
  type        = string
  validation {
    condition     = can(regex("^[0-9a-f-]{36}$", var.client_id_carga))
    error_message = "Debe ser un identificador de 36 caracteres."
  }
}

variable "id_panel" {
  description = "Identidad del panel, como recurso de Azure."
  type        = string
  validation {
    condition     = startswith(var.id_panel, "/subscriptions/")
    error_message = "Debe empezar por /subscriptions/."
  }
}

variable "client_id_panel" {
  description = "Identificador con el que el panel pide acceso a los datos."
  type        = string
  validation {
    condition     = can(regex("^[0-9a-f-]{36}$", var.client_id_panel))
    error_message = "Debe ser un identificador de 36 caracteres."
  }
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
