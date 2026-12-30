-- Tabla Usuarios (inicializada con 1 administrador para que este pueda hacer todo lo demás)
insert into usuarios (
  id,
  nombre,
  apellido_paterno,
  apellido_materno,
  numero_empleado,
  email,
  rol,
  dias_obligatorios,
  turno,
  area_division,
  clases_horarios
) select 
  au.id,
  'Andrés',
  'Córdova',
  'Cervantes',
  'ADM-001',
  au.email,
  'administrador',
  'Lun,Mar,Mie,Jue,Vie',
  'matutino',
  'Administración General',
  null
from auth.users au
where lower(au.email) = 'andcorcer2006@gmail.com'
on conflict (id) do nothing;

-- Tabla del Calendario 
insert into calendario (
  fecha,
  es_laborable,
  tipo_dia
) select
  dia::date as fecha,
  case
    when extract(isodow from dia) in (6, 7) then false
    else true
  end as es_laborable,
  case
    when extract(isodow from dia) in (6, 7) then 'no_laborable'
    else 'laborable'
  end as tipo_dia
from generate_series(
  '2027-01-01'::date,
  '2027-12-31'::date,
  '1 day'::interval
) as dia
on conflict (fecha) do nothing;
