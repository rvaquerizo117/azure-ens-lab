-- Tecnología: servicios informáticos (CPV 72), programas (48) y equipos (302).
select
    id,
    estado,
    case estado
        when 'PRE' then 'Anuncio previo'
        when 'PUB' then 'En plazo'
        when 'EV' then 'En evaluación'
        when 'ADJ' then 'Adjudicada'
        when 'RES' then 'Resuelta'
        when 'ANUL' then 'Anulada'
        else 'Otro (' || coalesce(estado, 'sin estado') || ')'
    end as estado_texto,
    titulo,
    organo,
    lugar,
    importe,
    fecha_limite,
    enlace,
    actualizado,
    adjudicaciones,
    coalesce({{ es_ciberseguridad('titulo') }}, false) as ciberseguridad
from {{ ref('licitaciones') }}
where len(list_filter(cpv, lambda c: regexp_matches(c, '^(72|48|302)'))) > 0
