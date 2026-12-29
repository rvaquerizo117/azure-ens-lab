{# Dice si una licitación es de ciberseguridad. Mira el título porque el código CPV no la distingue del
   resto de servicios informáticos. #}
{% macro es_ciberseguridad(columna) %}
regexp_matches(
    strip_accents(lower({{ columna }})),
    'ciberseg|ciberdefensa|ciberataque|seguridad (informatica|de la informacion|logica|perimetral)'
    || '|esquema nacional de seguridad|cortafuegos|firewall|antivirus|pentest'
    || '|\b(soc|siem|edr|xdr|ens|ccn)\b'
)
{% endmacro %}
