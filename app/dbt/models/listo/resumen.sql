select
    (select count(*) from {{ ref('licitaciones') }}) as total,
    count(*) as tecnologia,
    count(*) filter (where ciberseguridad) as ciberseguridad,
    count(*) filter (where estado = 'PUB' and fecha_limite >= current_date) as en_plazo,
    coalesce(sum(importe) filter (where estado = 'PUB' and fecha_limite >= current_date), 0)
        as importe_en_plazo
from {{ ref('licitaciones_tecnologia') }}
