-- Última barrera: si el filtro de privacidad.py falla, aquí se para la publicación.
-- Ningún adjudicatario puede contener algo con forma de DNI o NIE.
select id, a.empresa as texto
from {{ ref('licitaciones_tecnologia') }}, unnest(adjudicaciones) as t(a)
where regexp_matches(upper(a.empresa), '\b([0-9]{8}|[XYZ][0-9]{7})[ -]?[A-Z]\b')

union all

-- El título y el organismo son texto libre: solo cuenta si la letra corresponde al número, porque
-- una referencia interna con la misma forma no debe parar la carga.
select id, texto
from (
    select id, unnest([titulo, organo]) as texto
    from {{ ref('licitaciones_tecnologia') }}
)
where len(list_filter(
    regexp_extract_all(upper(texto), '\b(?:[0-9]{8}|[XYZ][0-9]{7})[ -]?[A-Z]\b'),
    lambda d: right(d, 1) = substr(
        'TRWAGMYFPDXBNJZSQVHLCKE',
        cast(translate(regexp_replace(d, '[ -]?[A-Z]$', ''), 'XYZ', '012') as integer) % 23 + 1,
        1
    )
)) > 0
