select id, importe
from {{ ref('licitaciones_tecnologia') }}
where importe < 0
