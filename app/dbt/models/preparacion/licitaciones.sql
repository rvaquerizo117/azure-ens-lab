-- Una fila por licitación: la fuente repite cada una cuando cambia, y vale la versión más reciente.
with cargadas as (
    select *
    from read_json(
        '{{ env_var("LIMPIO_RUTA") }}/*.jsonl.gz',
        format = 'newline_delimited',
        columns = {
            id: 'VARCHAR',
            estado: 'VARCHAR',
            titulo: 'VARCHAR',
            organo: 'VARCHAR',
            lugar: 'VARCHAR',
            importe: 'DECIMAL(18, 2)',
            cpv: 'VARCHAR[]',
            fecha_limite: 'DATE',
            enlace: 'VARCHAR',
            actualizado: 'TIMESTAMPTZ',
            adjudicaciones: 'STRUCT(empresa VARCHAR, importe DECIMAL(18, 2), fecha DATE)[]'
        }
    )
)

select *
from cargadas
qualify row_number() over (partition by id order by actualizado desc) = 1
