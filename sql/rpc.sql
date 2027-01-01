-- ------------------------------------------------------------------------------------------------------------------------------------------
-- FUNCIONES RPC
-- ------------------------------------------------------------------------------------------------------------------------------------------

-- actualizar_perfil_usuario_propio: Permite a un usuario autenticado actualizar su propio perfil, incluyendo email, días obligatorios, turno y clases/horarios.
-- actualizar_clase_profesor: Permite a un profesor actualizar su propia clase, incluyendo ayudante y estudiantes, pero no puede reasignar otro profesor.
-- actualizar_estatus_asistencia_propia: Permite a un usuario autenticado actualizar el estatus de su propia asistencia.
-- actualizar_asistencia_docente_ayudante: Permite a un docente o ayudante actualizar el estatus de la asistencia de su clase.
-- inscribirse_en_clase: Permite a un usuario autenticado (estudiante) inscribirse en una clase específica.
-- dar_de_baja_clase: Permite a un usuario autenticado (estudiante) dar de baja alguna de sus clases inscritas.
-- dar_de_baja_clase_ayudante: Permite a un ayudante dar de baja su participación en una clase específica.
-- inicializar_lista_clase: Permite a un docente o ayudante inicializar la lista de asistencia de una clase específica.
-- crear_clase: Permite a un administrador crear una nueva clase, especificando el profesor, ayudante y estudiantes.
-- eliminar_clase: Permite a un administrador eliminar una clase específica.
-- actualizar_clase: Permite a un administrador actualizar los detalles de una clase específica, incluyendo profesor, ayudante y estudiantes.
-- crear_dias_calendario: Permite a un administrador crear los días del calendario académico dentro de un rango dado.
-- modificar_dia_calendario: Permite a un administrador modificar un día específico del calendario académico.
-- inicializar_asistencia_docentes: Permite a un cron diario inicializar la asistencia de los docentes para un día específico del calendario académico.
-- inicializar_asistencia_docentes_admin: Permite al administrador inicializar la asistencia de los docentes para un día específico del calendario académico.
-- actualizar_usuario: Permite a un administrador actualizar los detalles de un usuario específico, incluyendo nombre, apellidos, número de empleado, rol, días obligatorios, turno y área/división.
-- consultar_asistencias_propias: Permite a un usuario autenticado consultar sus propias asistencias dentro de un rango de fechas, con opción de buscar por estatus y clase.
-- resumen_asistencias_propias: Permite a un usuario autenticado obtener un resumen de sus asistencias dentro de un rango de fechas, con opción de búsqueda por clase y estatus.
-- consultar_asistencias_clase: Permite a un usuario autenticado consultar las asistencias de una clase específica dentro de un rango de fechas, con opción de búsqueda por nombre, número de empleado o email.
-- resumen_asistencias_clase: Permite a un usuario autenticado obtener un resumen de las asistencias de una clase específica dentro de un rango de fechas, con opción de búsqueda por nombre, número de empleado o email.
-- consultar_asistencias_admin: Permite a un usuario autenticado (administrador) consultar las asistencias de todas las clases dentro de un rango de fechas, con opción de búsqueda por nombre, número de empleado, email, clase, y filtrado por docente o ayudante.
-- resumen_asistencias_admin: Permite a un usuario autenticado (administrador) obtener un resumen de las asistencias de todas las clases dentro de un rango de fechas, con opción de búsqueda por nombre, número de empleado, email, clase, y filtrado por docente o ayudante.
-- consultar_usuarios_criticos: Permite a un usuario autenticado (administrador o docente) consultar los usuarios que presentan incidencias críticas en sus asistencias, dentro de un márgen de fechas y con una búsqueda de un número dado de faltas.



-- Función para actualizar su propio perfil
create or replace function actualizar_perfil_usuario_propio(p_turno text default null)
returns usuarios
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid = auth.uid();
  v_actual usuarios%rowtype;
  v_resultado usuarios%rowtype;
begin
  if v_uid is null then 
    raise exception 'Usuario no autenticado';
  end if;

  if es_admin() then 
    raise exception 'Para "administradores" modifica el usuario mediante el flujo de administrador';
  end if;

  select * into v_actual from usuarios where id = v_uid;
  if not found then
    raise exception 'Perfil de usuario no encontrado';
  end if;

  if p_turno is not null and p_turno not in ('matutino', 'vespertino', 'mixto') then 
    raise exception 'Turno no válido, tiene que estar entre "matutino", "vespertino" o "mixto"';
  end if;

  update usuarios
  set
    dias_obligatorios = coalesce(p_dias_obligatorios, v_actual.dias_obligatorios),
    turno = coalesce(p_turno, v_actual.turno),
    clases_horarios = coalesce(p_clases_horarios, v_actual.clases_horarios)
  where id = v_uid
  returning * into v_resultado;

  return v_resultado;
end;
$$;

-- Se dan permisos para que los usuarios autenticados puedan ejecutar la función actualizar_perfil_usuario_propio
grant execute on function actualizar_perfil_usuario_propio(text) to authenticated;



-- Función para que un profesor actualice su clase
create or replace function actualizar_clase_profesor(
  p_clase_id uuid,
  p_profesor_id uuid,
  p_ayudante_profesor_id uuid,
  p_estudiantes_ids uuid[]
)
returns clases
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid = auth.uid();
  v_resultado clases%rowtype;
begin
  if v_uid is null then
    raise exception 'Usuario no autenticado';
  end if;

  if obtener_rol() <> 'profesor' then
    raise exception 'Solo un profesor puede ejecutar esta acción';
  end if;

  -- Un profesor solo puede dar de baja su clase, mas no reasignar el profesor (p_profesor_id debe ser null)
  if p_profesor_id is distinct from v_uid and p_profesor_id is not null then
    raise exception 'No se puede asignar otro profesor para la clase (solo dar de baja al profesor actual)';
  end if;

  update clases
  set
    profesor_id = p_profesor_id,
    ayudante_profesor_id = p_ayudante_profesor_id,
    estudiantes_ids = coalesce(p_estudiantes_ids, '{}')
  where id = p_clase_id
    and profesor_id = v_uid
  returning * into v_resultado;

  if not found then
    raise exception 'Clase no encontrada o no eres el profesor asignado a la clase';
  end if;

  return v_resultado;
end;
$$;

-- Se dan permisos para que los usuarios autenticados puedan ejecutar la función actualizar_clase_profesor
grant execute on function actualizar_clase_profesor(uuid, uuid, uuid, uuid[]) to authenticated;



-- Función para acualizar el estatus de la asistencia
create or replace function actualizar_estatus_asistencia_propia(
  p_asistencia_id uuid,
)
returns asistencia
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid = auth.uid();
  v_now_cdmx timestamp = now() at time zone 'America/Mexico_City';
  v_fecha_actual date = v_now_cdmx::date;
  v_hora_actual time = v_now_cdmx::time;
  v_asistencia asistencia%rowtype;
  v_clase clases%rowtype;
  v_estatus_obtenido varchar;
  v_resultado asistencia%rowtype;
begin
  if v_uid is null then
    raise exception 'Usuario no autenticado';
  end if;

  select *
  into v_asistencia
  from asistencia
  where id = p_asistencia_id
    and usuario_id = v_uid;

  if not found then
    raise exception 'Registro de asistencia no encontrado o no te pertenece';
  end if;

  if v_asistencia.fecha <> v_fecha_actual then
    raise exception 'No se puede actualizar la asistencia de un día diferente al actual';
  end if;

  if v_asistencia.estatus <> 'falta' then
    raise exception 'Esta asistencia ya se encuentra registrada con un estatus "%"',
      v_asistencia.estatus;
  end if;

  if v_asistencia.clase_id is not null then
    -- Asistencias de alumnos (se verifica que la clase exista y se determina el estatus según la hora de llegada)
    select *
    into v_clase
    from clases
    where id = v_asistencia.clase_id;

    if not found then
      raise exception 'Clase asociada a la asistencia no encontrada';
    end if;

    if v_hora_actual < v_clase.hora_inicio or v_hora_actual > v_clase.hora_fin then
      raise exception 'No se puede actualizar la asistencia fuera del horario de la clase';
    end if;

    if v_hora_actual <= v_clase.hora_inicio + interval '15 minutes' then
      v_estatus_obtenido := 'puntual';
    else
      v_estatus_obtenido := 'retardo';
    end if;

  else
    -- Asistencias docentes (puedan marcar su asistencia dentro del horario permitido) 
    if v_hora_actual < time '6:00:00' or v_hora_actual > time '22:00:00' then
      raise exception 'No se puede actualizar la asistencia fuera del horario permitido';
    end if;

    v_estatus_obtenido := 'puntual';
  end if;

  -- Actualizar el estatus de la asistencia con el estatus obtenido
  update asistencia
  set estatus = v_estatus_obtenido
  where id = v_asistencia.id
    and usuario_id = v_uid
  returning * into v_resultado;

  return v_resultado;
end;
$$;

-- Revocamos la versión anterior de la función actualizar_estatus_asistencia_propia si existiera
revoke all on function actualizar_estatus_asistencia_propia(uuid, varchar) from public, anon, authenticated;

-- Se dan permisos para que los usuarios autenticados puedan ejecutar la función actualizar_estatus_asistencia_propia
grant execute on function actualizar_estatus_asistencia_propia(uuid) to authenticated;



-- Función para que 'profesor' y 'ayudante_profesor' puedan modificar el estatus y las observaciones de las asistencias de sus clases
create or replace function actualizar_asistencia_docente(
  p_asistencia_id uuid,
  p_estatus varchar,
  p_observaciones text
)
returns asistencia
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid = auth.uid();
  v_rol text = obtener_rol();
  v_resultado asistencia%rowtype;
begin
  if v_uid is null then
    raise exception 'Usuario no autenticado';
  end if;

  if v_rol not in ('profesor', 'ayudante_profesor') then
    raise exception 'No tienes permisos de profesor o ayudante';
  end if;

  if p_estatus not in ('puntual', 'retardo', 'falta', 'justificacion') then
    raise exception 'Estatus de asistencia no válido, tiene que estar entre "puntual", "retardo", "falta" o "justificacion"';
  end if;

  update asistencia a
  set
    estatus = p_estatus,
    observaciones = p_observaciones
  from clases c
  where a.id = p_asistencia_id
    and c.id = a.clase_id
    and (
      c.profesor_id = v_uid
      or c.ayudante_profesor_id = v_uid
    )
  returning a.* into v_resultado;

  if not found then
    raise exception 'Asistencia no encontrada o no pertenece a una de tus clases';
  end if;

  return v_resultado;
end;
$$;

-- Se dan permisos para que los usuarios autenticados puedan ejecutar la función actualizar_asistencia_docente
grant execute on function actualizar_asistencia_docente(uuid, varchar, text) to authenticated;



-- Función para que el administrador actualice el estatus de asistencia de los docentes
create or replace function actualizar_asistencia_administrador(
  p_asistencia_id uuid,
  p_estatus varchar,
  p_observaciones text,
  p_eliminar_observaciones boolean default false
)
returns asistencia
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid = auth.uid();
  v_actual asistencia%rowtype;
  v_resultado asistencia%rowtype;
begin
  if v_uid is null then
    raise exception 'Usuario no autenticado';
  end if;

  if not coalesce(es_admin(), false) then
    raise exception 'No tienes permisos de administrador';
  end if;

  if p_estatus not in ('puntual', 'retardo', 'falta', 'justificacion') then
    raise exception 'Estatus de asistencia no válido, tiene que estar entre "puntual", "retardo", "falta" o "justificacion"';
  end if;

  select *
  into v_actual
  from asistencia
  where id = p_asistencia_id;

  if not found then
    raise exception 'Asistencia no encontrada';
  end if;

  update asistencia
  set
    estatus = p_estatus,
    observaciones = case when p_eliminar_observaciones then null else p_observaciones end
  where id = p_asistencia_id
  returning * into v_resultado;

  if not found then
    raise exception 'Error al actualizar la asistencia';
  end if;

  return v_resultado;
end;
$$;

-- Se dan permisos para que los usuarios autenticados puedan ejecutar la función actualizar_asistencia_administrador
grant execute on function actualizar_asistencia_administrador(uuid, varchar, text, boolean) to authenticated;



-- Función para que un 'estudiante' se inscriba a una clase
create or replace function inscribirse_en_clase(p_clase_id uuid)
returns clases
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_rol text := obtener_rol();
  v_resultado clases%rowtype;
begin
  if v_uid is null then
    raise exception 'Usuario no autenticado';
  end if;

  if v_rol <> 'estudiante' then
    raise exception 'Solo el rol "estudiante" puede inscribirse a clases por medio de esta función';
  end if;

  update clases
  set estudiantes_ids = array_append(coalesce(estudiantes_ids, '{}'), v_uid)
  where id = p_clase_id
    and not (v_uid = any(coalesce(estudiantes_ids, '{}')))
  returning * into v_resultado;

  if not found then
    raise exception 'No se encontró la clase o ya estas inscrito en ella';
  end if;

  return v_resultado;
end;
$$;

-- Se dan permisos para que los usuarios autenticados puedan ejecutar la función inscribirse_en_clase
grant execute on function inscribirse_en_clase(uuid) to authenticated;



-- Función para que un 'estudiante' se de de baja de una clase
create or replace function dar_de_baja_clase(p_clase_id uuid)
returns clases
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_rol text := obtener_rol();
  v_resultado clases%rowtype;
begin
  if v_uid is null then
    raise exception 'Usuario no autenticado';
  end if;

  if v_rol <> 'estudiante' then
    raise exception 'Solo el rol "estudiante" puede darse de baja de una clase por medio de esta función';
  end if;

  update clases
  set estudiantes_ids = array_remove(coalesce(estudiantes_ids, '{}'), v_uid)
  where id = p_clase_id
    and (v_uid = any(coalesce(estudiantes_ids, '{}')))
  returning * into v_resultado;

  if not found then
    raise exception 'No se encontró la clase o no estas inscrito en ella';
  end if;

  return v_resultado;
end;
$$;

-- Se dan permisos para que los usuarios autenticados puedan ejecutar la función dar_de_baja_clase
grant execute on function dar_de_baja_clase(uuid) to authenticated;



-- Función para que un 'ayudante_profesor' se retire de una clase
create or replace function dar_de_baja_clase_ayudante(p_clase_id uuid)
returns clases
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_rol text := obtener_rol();
  v_resultado clases%rowtype;
begin
  if v_uid is null then
    raise exception 'Usuario no autenticado';
  end if;

  if v_rol <> 'ayudante_profesor' then
    raise exception 'Solo el rol "ayudante_profesor" puede darse de baja de una clase por medio de esta función';
  end if;

  update clases
  set ayudante_profesor_id = null
  where id = p_clase_id
    and v_uid = ayudante_profesor_id
  returning * into v_resultado;

  if not found then
    raise exception 'No se encontró la clase o no estas inscrito en ella';
  end if;

  return v_resultado;
end;
$$;

-- Se dan permisos para que los usuarios autenticados puedan ejecutar la función dar_de_baja_clase_ayudante
grant execute on function dar_de_baja_clase_ayudante(uuid) to authenticated;



-- Función para que un 'profesor' abra la inicialice la lista de la clase
create or replace function inicializar_lista_clase(p_clase_id uuid)
returns setof asistencia
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_rol text := obtener_rol();
  v_es_admin boolean := es_admin();
  v_clase clases%rowtype;
  v_es_laborable boolean;
  v_now_cdmx timestamp := now() at time zone 'America/Mexico_City';
  v_fecha_cdmx date := v_now_cdmx::date;
  v_hora_cdmx time := v_now_cdmx::time;
  v_dia text;
  v_dia_coincide boolean;
  v_margen interval := '15 minutes';
begin
  if v_uid is null then
    raise exception 'Usuario no autenticado';
  end if;

  if not coalesce(v_es_admin, false) and v_rol not in ('profesor', 'ayudante_profesor') then
    raise exception 'Solo los roles "profesor", "ayudante_profesor" o ''administrador'' pueden inicializar la lista';
  end if;

  -- Obtenemos la clase correspondiente a la fecha y al ID proporcionado
  select *
  into v_clase
  from clases
  where id = p_clase_id;

  if not found then
    raise exception 'No se encontró la clase';
  end if;

  -- Checamos si el docente tiene permiso para inicializar la lista de esta clase
  if not coalesce(v_es_admin, false) 
  and v_clase.profesor_id is distinct from v_uid
  and v_clase.ayudante_profesor_id is distinct from v_uid
  then
    raise exception 'No se tienen los permisos necesarios para inicializar la lista de esta clase';
  end if;

  -- Verificamos que la fecha sea de un día laborable
  select es_laborable into v_es_laborable
  from calendario
  where fecha = v_fecha_cdmx;

  if not found or not coalesce(v_es_laborable, false) then
    raise exception 'La fecha proporcionada % no es un día laborable', v_fecha_cdmx;
  end if;

  -- Convertimos la fecha proporcionada a día de la semana
  v_dia := case extract(isodow from v_fecha_cdmx)
    when 1 then 'Lun'
    when 2 then 'Mar'
    when 3 then 'Mie'
    when 4 then 'Jue'
    when 5 then 'Vie'
    when 6 then 'Sab'
    when 7 then 'Dom'
  end;

  -- Verificamos que la fecha proporcionada corresponda a uno de los días de clase establecidos para la clase
  select exists (
    select 1
    from unnest(string_to_array(normalizar_dias_clase(v_clase.dias_clase), ',')) as dia
    where dia = v_dia
  )
  into v_dia_coincide;

  if not coalesce(v_dia_coincide, false) then
    raise exception 'La fecha actual % no coincide con los días de clase %', v_fecha_cdmx, v_clase.dias_clase;
  end if;

  -- Checamos si la ventana horaria de la clase coincide con la hora
  if v_hora_cdmx < (v_clase.hora_inicio - v_margen)
  or v_hora_cdmx > v_clase.hora_final then
    raise exception 'La hora proporcionada % no coincide con la ventana horaria de la clase (% - %)', v_hora_cdmx, v_clase.hora_inicio, v_clase.hora_final;
  end if;

  -- Se verifica que existan estudiantes para la clase
  if coalesce(array_length(v_clase.estudiantes_ids, 1), 0) = 0 then
    raise exception 'No existen estudiantes inscritos para la clase % para iniciar la lista', v_clase.id;
  end if;

  -- Realizamos un registro de asistencia para cada estudiante de la clase inicializado como 'falta'
  insert into asistencia (
    usuario_id, 
    clase_id, 
    fecha, 
    estatus
    )
    select 
    estudiante_id,
    v_clase.id,
    v_fecha_cdmx,
    'falta'
    from unnest(v_clase.estudiantes_ids) as estudiante_id
    on conflict (usuario_id, clase_id, fecha) do nothing;

  -- Retornamos las filas de asistencia recién insertadas o existentes para la clase y fecha proporcionadas
    return query
    select *
    from asistencia
    where clase_id = v_clase.id
      and fecha = v_fecha_cdmx
    order by registro_en asc;
end;
$$;

-- Se dan permisos para que los usuarios autenticados puedan ejecutar la función inicializar_lista_clase
grant execute on function inicializar_lista_clase(uuid) to authenticated;



-- Función para crear una nueva clase en el sistema (administrador)
create or replace function crear_clase(
  p_clave varchar,
  p_nombre varchar,
  p_dias_clase text,
  p_hora_inicio time,
  p_hora_final time,
  p_profesor_id uuid default null,
  p_ayudante_profesor_id uuid default null
)
returns clases
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_resultado clases%rowtype;
begin
  if v_uid is null then
    raise exception 'Usuario no autenticado';
  end if;

  if not coalesce(es_admin(), false) then
    raise exception 'Solo el rol "administrador" puede crear una clase';
  end if;

  if p_hora_inicio >= p_hora_final then
    raise exception 'La hora de inicio debe ser menor que la hora final';
  end if;

  if p_profesor_id is not null and not exists (
    select 1
    from usuarios
    where id = p_profesor_id
  )
  then
    raise exception 'El profesor proporcionado no existe';
  end if;

  if p_ayudante_profesor_id is not null and not exists (
    select 1
    from usuarios
    where id = p_ayudante_profesor_id
  )
  then
    raise exception 'El ayudante proporcionado no existe';
  end if;
  

  insert into clases (
    profesor_id,
    ayudante_profesor_id,
    clave,
    nombre,
    dias_clase,
    hora_inicio,
    hora_final,
    estudiantes_ids
  ) values (
    p_profesor_id,
    p_ayudante_profesor_id,
    p_clave,
    p_nombre,
    normalizar_dias_clase(p_dias_clase),
    p_hora_inicio,
    p_hora_final,
    '{}'
  )

  returning * into v_resultado;

  return v_resultado;
end;
$$;

-- Se dan permisos para que los usuarios autenticados puedan ejecutar la función crear_clase
grant execute on function crear_clase(varchar, varchar, text, time, time, uuid, uuid) to authenticated;



-- Función para eliminar una clase en el sistema (administrador)
create or replace function eliminar_clase(p_clase_id uuid)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_clase_eliminada uuid;
begin
  if v_uid is null then
    raise exception 'Usuario no autenticado';
  end if;

  if not coalesce(es_admin(), false) then
    raise exception 'Solo el rol "administrador" puede eliminar una clase';
  end if;

  delete from clases
  where id = p_clase_id
  returning id into v_clase_eliminada;

  if v_clase_eliminada is null then
    raise exception 'La clase proporcionada no existe';
  end if;

  return v_clase_eliminada;
end;
$$;

-- Se dan permisos para que los usuarios autenticados puedan ejecutar la función eliminar_clase
grant execute on function eliminar_clase(uuid) to authenticated;



-- Función para actualizar una clase en el sistema (administrador)
create or replace function actualizar_clase(
  p_clase_id uuid,
  p_profesor_id uuid default null,
  p_eliminar_profesor boolean default false,
  p_ayudante_profesor_id uuid default null,
  p_eliminar_ayudante boolean default false,
  p_clave varchar default null,
  p_nombre varchar default null,
  p_dias_clase text default null,
  p_hora_inicio time default null,
  p_hora_final time default null,
  p_estudiantes_ids uuid[] default null
)
returns clases
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_clase_actual clases%rowtype;
  v_nuevo_profesor uuid;
  v_nuevo_ayudante uuid;
  v_dias_entrada text;
  v_nuevos_dias text;
  v_dias_totales int;
  v_dias_validos int;
  v_nueva_hora_inicio time;
  v_nueva_hora_final time;
  v_resultado clases%rowtype;
begin
  if auth.uid() is null then
    raise exception 'Usuario no autenticado';
  end if;

  if not coalesce(es_admin(), false) then
    raise exception 'Solo el rol "administrador" puede actualizar una clase';
  end if;

  select *
  into v_clase_actual
  from clases
  where id = p_clase_id;

  if not found then
    raise exception 'La clase proporcionada no existe';
  end if;

  v_nuevo_profesor := case
    when p_eliminar_profesor then null
    else coalesce(p_profesor_id, v_clase_actual.profesor_id)
  end;

  v_nuevo_ayudante := case
    when p_eliminar_ayudante then null
    else coalesce(p_ayudante_profesor_id, v_clase_actual.ayudante_profesor_id)
  end;
  
  v_dias_entrada := coalesce(nullif(trim(p_dias_clase), ''), v_clase_actual.dias_clase);

  select
    count(*),
    count(*) filter (where trim(dia) in ('Lun', 'Mar', 'Mie', 'Jue', 'Vie', 'Sab', 'Dom')),
    string_agg(distinct trim(dia), ',' order by array_position(array['Lun', 'Mar', 'Mie', 'Jue', 'Vie', 'Sab', 'Dom'], trim(dia))) filter (where trim(dia) in ('Lun', 'Mar', 'Mie', 'Jue', 'Vie', 'Sab', 'Dom')) as dias_validos
    into v_dias_totales,
    v_dias_validos,
    v_nuevos_dias
    from unnest(string_to_array(v_dias_entrada, ',')) as dia;

  if v_dias_totales = 0 or v_dias_totales <> v_dias_validos or v_nuevos_dias is null then
    raise exception 'Los días de clase proporcionados no son válidos';
  end if;

  v_nueva_hora_inicio := coalesce(p_hora_inicio, v_clase_actual.hora_inicio);
  v_nueva_hora_final := coalesce(p_hora_final, v_clase_actual.hora_final);

  if v_nueva_hora_inicio >= v_nueva_hora_final then
    raise exception 'La hora de inicio debe ser anterior a la hora de finalización';
  end if;

  if v_nuevo_profesor is not null and not exists (
    select 1
    from usuarios
    where id = v_nuevo_profesor
  ) then
    raise exception 'El profesor proporcionado no existe';
  end if;
  
  if v_nuevo_ayudante is not null and not exists (
    select 1
    from usuarios
    where id = v_nuevo_ayudante
  ) then
    raise exception 'El ayudante proporcionado no existe';
  end if;

  -- Actualizar la clase con los nuevos valores
  update clases
  set profesor_id = v_nuevo_profesor,
      ayudante_profesor_id = v_nuevo_ayudante,
      clave = coalesce(p_clave, v_clase_actual.clave),
      nombre = coalesce(p_nombre, v_clase_actual.nombre),
      dias_clase = v_nuevos_dias,
      hora_inicio = v_nueva_hora_inicio,
      hora_final = v_nueva_hora_final,
      estudiantes_ids = coalesce(p_estudiantes_ids, v_clase_actual.estudiantes_ids)
  where id = p_clase_id
  returning *
  into v_resultado;

  return v_resultado;
end;
$$;

-- Se dan permisos para que los usuarios autenticados puedan ejecutar la función actualizar_clase
grant execute on function actualizar_clase(uuid, uuid, boolean, uuid, boolean, varchar, varchar, text, time, time, uuid[]) to authenticated;



-- Función para crear los días dado un rango para calendario (administrador)
create or replace function crear_dias_calendario(p_fecha_inicio date, p_fecha_fin date)
returns setof calendario
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid = auth.uid();
begin
  if auth.uid() is null then
    raise exception 'Usuario no autenticado';
  end if;

  if not coalesce(es_admin(), false) then
    raise exception 'Solo el rol "administrador" puede poblar el calendario con días';
  end if;

  if p_fecha_fin < p_fecha_inicio then
    raise exception 'La fecha de fin (%), debe ser posterior a la fecha de inicio (%)', p_fecha_fin, p_fecha_inicio;
  end if;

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
    p_fecha_inicio,
    p_fecha_fin,
    '1 day'::interval
  ) as dia
  on conflict (fecha) do nothing;

  return query
  select *
  from calendario
  where fecha between p_fecha_inicio and p_fecha_fin
  order by fecha asc;
end;
$$;

-- Se dan permisos para que los usuarios autenticados puedan ejecutar la función crear_dias_calendario
grant execute on function crear_dias_calendario(date, date) to authenticated;




-- Función para modificar el estado de los días en el calendario (administrador)
create or replace function modificar_dia_calendario(
  p_fecha date,
  p_tipo_dia text default null
)
returns calendario
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid = auth.uid();
  v_actual calendario%rowtype;
  v_es_laborable boolean;
  v_tipo_dia text;
  v_resultado calendario%rowtype;
begin
  if auth.uid() is null then
    raise exception 'Usuario no autenticado';
  end if;

  if not coalesce(es_admin(), false) then
    raise exception 'Solo el rol "administrador" puede modificar el calendario';
  end if;

  select *
  into v_actual
  from calendario
  where fecha = p_fecha;

  if not found then
    raise exception 'El día (%) no existe en el calendario', p_fecha;
  end if;

  v_tipo_dia := coalesce(nullif(trim(p_tipo_dia), ''), v_actual.tipo_dia);

  if v_tipo_dia not in ('laborable', 'no_laborable', 'inhabil', 'vacaciones') then
    raise exception 'Tipo de día inválido: %. Debe ser uno de los siguientes valores: laborable, no_laborable, inhabil, vacaciones', v_tipo_dia;
  end if;

  if v_tipo_dia = 'laborable' then
    v_es_laborable := true;
  else
    v_es_laborable := false;
  end if;

  update calendario
  set
    es_laborable = v_es_laborable,
    tipo_dia = v_tipo_dia
  where fecha = p_fecha
  returning *
  into v_resultado;

  return v_resultado;
end;
$$;

-- Se dan permisos para que los usuarios autenticados puedan ejecutar la función modificar_dia_calendario
grant execute on function modificar_dia_calendario(date, text) to authenticated;



-- Función para que el cron diario en Supabase inicialice la lista para personal ('profesor' y 'ayudante_profesor') para un dado día
create or replace function inicializar_asistencia_docentes(p_fecha date default (now() at time zone 'America/Mexico_City')::date)
returns setof asistencia
language plpgsql
security definer
set search_path = public
as $$
declare
  v_es_laborable boolean;
begin

  -- Obtenemos el estatus del día de la fecha proporcionada en el calendario
  select es_laborable
  into v_es_laborable
  from calendario
  where fecha = p_fecha;

  if not found or not coalesce(v_es_laborable, false) then
    raise exception 'La fecha proporcionada % no es un día laborable en el calendario', p_fecha;
  end if;

  insert into asistencia (
    usuario_id,
    clase_id,
    fecha,
    estatus
  )
  select 
    u.id,
    null,
    p_fecha,
    'falta'
  from usuarios u
  where u.rol in ('profesor', 'ayudante_profesor')
  on conflict (usuario_id, clase_id, fecha) do nothing;

  return query
  select *
  from asistencia
  where clase_id is null
    and fecha = p_fecha
  order by registro_en asc;
end;
$$;

-- Se revocan los permisos para que los usuarios autenticados puedan ejecutar la función inicializar_asistencia_docentes
revoke all on function inicializar_asistencia_docentes(date) from public, anon, authenticated;



-- Función para que un 'administrador' abra la inicialice la lista para personal ('profesor' y 'ayudante_profesor') para un dado día
create or replace function inicializar_asistencia_docentes_admin(p_fecha date default (now() at time zone 'America/Mexico_City')::date)
returns setof asistencia
language plpgsql
security definer
set search_path = public
as $$
begin

  -- Solo los usuarios con rol "administrador" o por medio de un cron diario en supabase se puede inicializar la lista de asistencia para los docentes
  if auth.uid() is not null and not coalesce(es_admin(), false) then
    raise exception 'Solo el rol "administrador" puede inicializar la lista de asistencia para los docentes';
  end if;

  return query
  select *
    from inicializar_asistencia_docentes(p_fecha);
end;
$$;

-- Se dan permisos para que los usuarios autenticados puedan ejecutar la función inicializar_asistencia_docentes_admin
grant execute on function inicializar_asistencia_docentes_admin(date) to authenticated;



-- Función para que un 'administrador' actualice los datos de un usuario en la tabla 'usuarios'
create or replace function actualizar_usuario(
  p_usuario_id uuid,
  p_nombre varchar default null,
  p_apellido_paterno varchar default null,
  p_apellido_materno varchar default null,
  p_numero_empleado varchar default null,
  p_rol varchar default null,
  p_dias_obligatorios text default null,
  p_turno varchar default null,
  p_area_division varchar default null
)
returns usuarios
language plpgsql
security definer
set search_path = public
as $$
declare
  v_actual usuarios%rowtype;
  v_rol_nuevo varchar;
  v_turno_nuevo varchar;
  v_resultado usuarios%rowtype;
begin
  if auth.uid() is null then
    raise exception 'Usuario no autenticado';
  end if;

  if not coalesce(es_admin(), false) then
    raise exception 'Solo el rol "administrador" puede modificar los usuarios';
  end if;

  select *
  into v_actual
  from usuarios
  where id = p_usuario_id;

  if not found then
    raise exception 'Usuario no encontrado';
  end if;

  v_rol_nuevo := coalesce(nullif(trim(p_rol), ''), v_actual.rol);
  if v_rol_nuevo not in ('administrador', 'profesor', 'ayudante_profesor', 'estudiante') then
    raise exception 'Rol inválido: (%)', v_rol_nuevo;
  end if;

  v_turno_nuevo := coalesce(nullif(trim(p_turno), ''), v_actual.turno);
  if v_turno_nuevo is not null and v_turno_nuevo not in ('matutino', 'vespertino', 'mixto') then
    raise exception 'Turno inválido: (%)', v_turno_nuevo;
  end if;

  update usuarios
  set nombre = coalesce(nullif(trim(p_nombre), ''), v_actual.nombre),
      apellido_paterno = coalesce(nullif(trim(p_apellido_paterno), ''), v_actual.apellido_paterno),
      apellido_materno = coalesce(nullif(trim(p_apellido_materno), ''), v_actual.apellido_materno),
      numero_empleado = coalesce(nullif(trim(p_numero_empleado), ''), v_actual.numero_empleado),
      rol = v_rol_nuevo,
      dias_obligatorios = coalesce(nullif(trim(p_dias_obligatorios), ''), v_actual.dias_obligatorios),
      turno = v_turno_nuevo,
      area_division = coalesce(nullif(trim(p_area_division), ''), v_actual.area_division)
  where id = p_usuario_id
  returning *
  into v_resultado;

  return v_resultado;
 
end;
$$;

-- Se dan permisos para que los usuarios autenticados puedan ejecutar la función actualizar_usuario
grant execute on function actualizar_usuario(uuid, varchar, varchar, varchar, varchar, varchar, text, varchar, varchar) to authenticated;



-- Función para consultar las asistencias propias con filtros de fecha, clase y estatus
create or replace function consultar_asistencias_propias(
  p_fecha_inicio date default null,
  p_fecha_fin date default null,
  p_clase_id uuid default null,
  p_estatus varchar default null
)
returns table (
  asistencia_id uuid,
  usuario_id uuid,
  clase_id uuid,
  clase_clave varchar,
  clase_nombre varchar,
  fecha date,
  estatus varchar,
  observaciones text,
  registro_en timestamptz
)
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_rol text := obtener_rol();
begin
  if auth.uid() is null then
    raise exception 'Usuario no autenticado';
  end if;

  if v_rol = 'administrador' then
    return;
  end if;

  return query
  select 
    a.id as asistencia_id,
    a.usuario_id,
    a.clase_id,
    c.clave as clase_clave,
    c.nombre as clase_nombre,
    a.fecha,
    a.estatus,
    a.observaciones,
    a.registro_en
  from asistencia a
  left join clases c on c.id = a.clase_id
  where a.usuario_id = v_uid
    and (p_fecha_inicio is null or a.fecha >= p_fecha_inicio)
    and (p_fecha_fin is null or a.fecha <= p_fecha_fin)
    and (p_clase_id is null or a.clase_id = p_clase_id)
    and (p_estatus is null or a.estatus = p_estatus)
  order by a.fecha desc, a.registro_en desc;
end;
$$;

-- Se dan permisos para que los usuarios autenticados puedan ejecutar la función consultar_asistencias_propias
grant execute on function consultar_asistencias_propias(date, date, uuid, varchar) to authenticated;



-- Función para consultar los números o resumenes generalizados de la función consultar_asistencias_propias
create or replace function resumen_asistencias_propias(
  p_fecha_inicio date default null,
  p_fecha_fin date default null,
  p_clase_id uuid default null
)
returns table (
  total_registros bigint,
  puntuales bigint,
  porcentaje_asistencias numeric(5, 2),
  faltas bigint,
  porcentaje_faltas numeric(5, 2),
  retardos bigint,
  justificaciones bigint
)
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_rol text := obtener_rol();
begin
  if auth.uid() is null then
    raise exception 'Usuario no autenticado';
  end if;

  if v_rol = 'administrador' then
    return;
  end if;

  return query
  select 
    count(*) as total_registros,
    count(*) filter (where a.estatus = 'puntual') as puntuales,
    round(100.0 * count(*) filter (where a.estatus in ('puntual', 'retardo', 'justificacion')) / nullif(count(*), 0), 2) as porcentaje_asistencias,
    count(*) filter (where a.estatus = 'falta') as faltas,
    round(100.0 * count(*) filter (where a.estatus = 'falta') / nullif(count(*), 0), 2) as porcentaje_faltas,
    count(*) filter (where a.estatus = 'retardo') as retardos,
    count(*) filter (where a.estatus = 'justificacion') as justificaciones
  from asistencia a
  where a.usuario_id = v_uid
    and (p_fecha_inicio is null or a.fecha >= p_fecha_inicio)
    and (p_fecha_fin is null or a.fecha <= p_fecha_fin)
    and (p_clase_id is null or a.clase_id = p_clase_id)
  ;
end;
$$;

-- Se dan permisos para que los usuarios autenticados puedan ejecutar la función resumen_asistencias_propias
grant execute on function resumen_asistencias_propias(date, date, uuid) to authenticated;



-- Función para consultar las asistencias de una clase con filtros de búsqueda
create or replace function consultar_asistencias_clase(
  p_fecha_inicio date default null,
  p_fecha_fin date default null,
  p_clase_id uuid default null,
  p_estatus varchar default null,
  p_busqueda text default null
)
returns table (
  asistencia_id uuid,
  usuario_id uuid,
  nombre_completo text,
  numero_empleado varchar,
  rol varchar,
  fecha date,
  estatus varchar,
  observaciones text,
  registro_en timestamptz
)
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_rol text := obtener_rol();
  v_es_admin boolean := es_admin();
  v_autorizado boolean;
  v_busqueda text := nullif(trim(p_busqueda), '');
begin
  if auth.uid() is null then
    raise exception 'Usuario no autenticado';
  end if;
  
  if p_clase_id is null then
    raise exception 'Debe proporcionar el ID de la clase';
  end if;

  select v_es_admin or 
  (v_rol in ('profesor', 'ayudante_profesor')) and (c.profesor_id = v_uid or c.ayudante_profesor_id = v_uid)
  into v_autorizado
  from clases c
  where c.id = p_clase_id;

  if not found then 
    raise exception 'No se encontró la clase proporcionada';
  end if;

  if not coalesce(v_autorizado, false) then
    raise exception 'No está autorizado para consultar las asistencias de esta clase';
  end if;

  return query
  select 
    a.id as asistencia_id,
    u.id as usuario_id,
    trim(concat_ws(' ', u.nombre, u.apellido_paterno, u.apellido_materno)) as nombre_completo,
    u.numero_empleado,
    u.rol,
    a.fecha,
    a.estatus,
    a.observaciones,
    a.registro_en
  from asistencia a
  join usuarios u on u.id = a.usuario_id
  where a.clase_id = p_clase_id
    and (p_fecha_inicio is null or a.fecha >= p_fecha_inicio)
    and (p_fecha_fin is null or a.fecha <= p_fecha_fin)
    and (p_estatus is null or a.estatus = p_estatus)
    and (
      v_busqueda is null
      or unaccent(u.nombre) ilike '%' || unaccent(v_busqueda) || '%'
      or unaccent(coalesce(u.apellido_paterno, '')) ilike '%' || unaccent(v_busqueda) || '%'
      or unaccent(coalesce(u.apellido_materno, '')) ilike '%' || unaccent(v_busqueda) || '%'
      or u.numero_empleado ilike '%' || v_busqueda || '%'
      or u.email ilike '%' || v_busqueda || '%'
    )
  order by a.fecha desc, nombre_completo asc;
end;
$$;

-- Se dan permisos para que los usuarios autenticados puedan ejecutar la función consultar_asistencias_clase
grant execute on function consultar_asistencias_clase(date, date, uuid, varchar, text) to authenticated;



-- Función para consultar los números o resumenes generalizados de la función consultar_asistencias_clase
create or replace function resumen_asistencias_clase(
  p_fecha_inicio date default null,
  p_fecha_fin date default null,
  p_clase_id uuid default null,
  p_busqueda text default null
)
returns table (
  total_registros bigint,
  puntuales bigint,
  porcentaje_asistencias numeric(5, 2),
  faltas bigint,
  porcentaje_faltas numeric(5, 2),
  retardos bigint,
  justificaciones bigint
)
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_rol text := obtener_rol();
  v_es_admin boolean := es_admin();
  v_autorizado boolean;
  v_busqueda text := nullif(trim(p_busqueda), '');
begin
  if auth.uid() is null then
    raise exception 'Usuario no autenticado';
  end if;

  if p_clase_id is null then
    raise exception 'Debe proporcionar el ID de la clase';
  end if;

  select v_es_admin or 
  (v_rol in ('profesor', 'ayudante_profesor')) and (c.profesor_id = v_uid or c.ayudante_profesor_id = v_uid)
  into v_autorizado
  from clases c
  where c.id = p_clase_id;

  if not found then 
    raise exception 'No se encontró la clase proporcionada';
  end if;

  if not coalesce(v_autorizado, false) then
    raise exception 'No está autorizado para consultar las asistencias de esta clase';
  end if;

  return query
  select 
    count(*) as total_registros,
    count(*) filter (where a.estatus = 'puntual') as puntuales,
    round(100.0 * count(*) filter (where a.estatus in ('puntual', 'retardo', 'justificacion')) / nullif(count(*), 0), 2) as porcentaje_asistencias,
    count(*) filter (where a.estatus = 'falta') as faltas,
    round(100.0 * count(*) filter (where a.estatus = 'falta') / nullif(count(*), 0), 2) as porcentaje_faltas,
    count(*) filter (where a.estatus = 'retardo') as retardos,
    count(*) filter (where a.estatus = 'justificacion') as justificaciones
  from asistencia a
  join usuarios u on u.id = a.usuario_id
  where a.clase_id = p_clase_id
    and (p_fecha_inicio is null or a.fecha >= p_fecha_inicio)
    and (p_fecha_fin is null or a.fecha <= p_fecha_fin)
    and (
      v_busqueda is null
      or unaccent(u.nombre) ilike '%' || unaccent(v_busqueda) || '%'
      or unaccent(coalesce(u.apellido_paterno, '')) ilike '%' || unaccent(v_busqueda) || '%'
      or unaccent(coalesce(u.apellido_materno, '')) ilike '%' || unaccent(v_busqueda) || '%'
      or u.numero_empleado ilike '%' || v_busqueda || '%'
      or u.email ilike '%' || v_busqueda || '%'
    )
  ;
end;
$$;

-- Se dan permisos para que los usuarios autenticados puedan ejecutar la función resumen_asistencias_clase
grant execute on function resumen_asistencias_clase(date, date, uuid, text) to authenticated;



-- Función para consultar todas las asistencias
create or replace function consultar_asistencias_admin(
  p_fecha_inicio date default null,
  p_fecha_fin date default null,
  p_rol varchar default null,
  p_area_division varchar default null,
  p_estatus varchar default null,
  p_busqueda text default null,
  p_clase_id uuid default null,
  p_solo_docente boolean default false,
  p_solo_estudiante boolean default false
)
returns table (
  asistencia_id uuid,
  usuario_id uuid,
  nombre_completo text,
  numero_empleado varchar,
  area_division varchar,
  rol varchar,
  clase_id uuid,
  clase_clave varchar,
  clase_nombre varchar,
  fecha date,
  estatus varchar,
  observaciones text,
  registro_en timestamptz
)
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_busqueda text := nullif(trim(p_busqueda), '');
begin
  if auth.uid() is null then
    raise exception 'Usuario no autenticado';
  end if;

  if not coalesce(es_admin(), false) then
    raise exception 'Solo el rol "administrador" puede realizar esta consulta';
  end if;

  if p_solo_docente and p_solo_estudiante then 
    raise exception 'No se puede filtrar simultáneamente solo docentes y solo estudiantes';
  end if;

  return query
  select 
    a.id as asistencia_id,
    u.id as usuario_id,
    trim(concat_ws(' ', u.nombre, u.apellido_paterno, u.apellido_materno)) as nombre_completo,
    u.numero_empleado,
    u.area_division,
    u.rol,
    a.clase_id,
    c.clave as clase_clave,
    c.nombre as clase_nombre,
    a.fecha,
    a.estatus,
    a.observaciones,
    a.registro_en
  from asistencia a
  join usuarios u on u.id = a.usuario_id
  left join clases c on c.id = a.clase_id
  where (p_rol is null or p_rol = u.rol)
    and (p_area_division is null or p_area_division = u.area_division)
    and (p_fecha_inicio is null or a.fecha >= p_fecha_inicio)
    and (p_fecha_fin is null or a.fecha <= p_fecha_fin)
    and (p_estatus is null or a.estatus = p_estatus)
    and (
      (p_solo_docente and a.clase_id is null)
      or (not p_solo_docente and (p_clase_id is null or p_clase_id = a.clase_id))
    )
    and (
      (p_solo_estudiante and a.clase_id is not null)
      or (not p_solo_estudiante and (p_clase_id is null or p_clase_id = a.clase_id))
    )
    and (
      v_busqueda is null
      or unaccent(u.nombre) ilike '%' || unaccent(v_busqueda) || '%'
      or unaccent(coalesce(u.apellido_paterno, '')) ilike '%' || unaccent(v_busqueda) || '%'
      or unaccent(coalesce(u.apellido_materno, '')) ilike '%' || unaccent(v_busqueda) || '%'
      or u.numero_empleado ilike '%' || v_busqueda || '%'
      or u.email ilike '%' || v_busqueda || '%'
      or c.clave ilike '%' || v_busqueda || '%'
      or c.nombre ilike '%' || v_busqueda || '%'
    )
  order by a.fecha desc, nombre_completo asc;
end;
$$;

-- Se dan permisos para que los usuarios autenticados puedan ejecutar la función consultar_asistencias_admin
grant execute on function consultar_asistencias_admin(date, date, varchar, varchar, varchar, text, uuid, boolean, boolean) to authenticated;



-- Función para consultar los números o resumenes generalizados de la función consultar_asistencias_admin
create or replace function resumen_asistencias_admin(
  p_fecha_inicio date default null,
  p_fecha_fin date default null,
  p_rol varchar default null,
  p_area_division varchar default null,
  p_busqueda text default null,
  p_clase_id uuid default null,
  p_solo_docente boolean default false,
  p_solo_estudiante boolean default false
)
returns table (
  total_registros bigint,
  puntuales bigint,
  porcentaje_asistencias numeric(5, 2),
  faltas bigint,
  porcentaje_faltas numeric(5, 2),
  retardos bigint,
  justificaciones bigint
)
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_busqueda text := nullif(trim(p_busqueda), '');
begin
  if auth.uid() is null then
    raise exception 'Usuario no autenticado';
  end if;

  if not coalesce(es_admin(), false) then
    raise exception 'Solo el rol "administrador" puede realizar esta consulta';
  end if;

  if p_solo_docente and p_solo_estudiante then 
    raise exception 'No se puede filtrar simultáneamente solo docentes y solo estudiantes';
  end if;

  return query
  select 
    count(*) as total_registros,
    count(*) filter (where a.estatus = 'puntual') as puntuales,
    round(100.0 * count(*) filter (where a.estatus in ('puntual', 'retardo', 'justificacion')) / nullif(count(*), 0), 2) as porcentaje_asistencias,
    count(*) filter (where a.estatus = 'falta') as faltas,
    round(100.0 * count(*) filter (where a.estatus = 'falta') / nullif(count(*), 0), 2) as porcentaje_faltas,
    count(*) filter (where a.estatus = 'retardo') as retardos,
    count(*) filter (where a.estatus = 'justificacion') as justificaciones
  from asistencia a
  join usuarios u on u.id = a.usuario_id
  left join clases c on c.id = a.clase_id
  where (p_rol is null or p_rol = u.rol)
    and (p_area_division is null or p_area_division = u.area_division)
    and (p_fecha_inicio is null or a.fecha >= p_fecha_inicio)
    and (p_fecha_fin is null or a.fecha <= p_fecha_fin)
    and (
      (p_solo_docente and a.clase_id is null)
      or (not p_solo_docente and (p_clase_id is null or p_clase_id = a.clase_id))
    )
    and (
      (p_solo_estudiante and a.clase_id is not null)
      or (not p_solo_estudiante and (p_clase_id is null or p_clase_id = a.clase_id))
    )
    and (
      v_busqueda is null
      or unaccent(u.nombre) ilike '%' || unaccent(v_busqueda) || '%'
      or unaccent(coalesce(u.apellido_paterno, '')) ilike '%' || unaccent(v_busqueda) || '%'
      or unaccent(coalesce(u.apellido_materno, '')) ilike '%' || unaccent(v_busqueda) || '%'
      or u.numero_empleado ilike '%' || v_busqueda || '%'
      or u.email ilike '%' || v_busqueda || '%'
      or c.clave ilike '%' || v_busqueda || '%'
      or c.nombre ilike '%' || v_busqueda || '%'
    );
end;
$$;

-- Se dan permisos para que los usuarios autenticados puedan ejecutar la función resumen_asistencias_admin
grant execute on function resumen_asistencias_admin(date, date, varchar, varchar, text, uuid, boolean, boolean) to authenticated;



-- Función para retornar los usuarios en estado crítico (faltas recurrentes)
create or replace function consultar_usuarios_criticos(
  p_margen_busqueda int default 30,
  p_min_faltas int default 3,
  p_rol varchar default null,
  p_clase_id uuid default null
)
returns table(
  usuario_id uuid,
  nombre_completo text,
  numero_empleado varchar,
  rol varchar,
  area_division varchar,
  total_registros bigint,
  porcentaje_asistencias numeric(5, 2),
  faltas bigint,
  porcentaje_faltas numeric(5, 2),
  retardos bigint,
  justificaciones bigint,
  ultima_falta date
)
language plpgsql
security definer
set search_path = public
as $$
declare 
  v_uid uuid := auth.uid();
  v_es_admin boolean := es_admin();
  v_es_docente boolean := obtener_rol() in ('profesor', 'ayudante_profesor');
  v_fecha_corte date := (now() at time zone 'America/Mexico_City')::date - p_margen_busqueda;
begin
  if auth.uid() is null then
    raise exception 'Usuario no autenticado';
  end if;

  return query
  select
    u.id as usuario_id,
    trim(concat_ws(' ', u.nombre, u.apellido_paterno, u.apellido_materno)) as nombre_completo,
    u.numero_empleado,
    u.rol,
    u.area_division,
    count(*) as total_registros,
    round(100.0 * count(*) filter (where a.estatus in ('puntual', 'retardo', 'justificacion')) / nullif(count(*), 0), 2) as porcentaje_asistencias,
    count(*) filter (where a.estatus = 'falta') as faltas,
    round(100.0 * count(*) filter (where a.estatus = 'falta') / nullif(count(*), 0), 2) as porcentaje_faltas,
    count(*) filter (where a.estatus = 'retardo') as retardos,
    count(*) filter (where a.estatus = 'justificacion') as justificaciones,
    max(a.fecha) filter (where a.estatus = 'falta') as ultima_falta
  from asistencia a
  join usuarios u on u.id = a.usuario_id
  where a.fecha >= v_fecha_corte
    and (p_rol is null or p_rol = u.rol)
    and (p_clase_id is null or p_clase_id = a.clase_id)
    and (
      v_es_admin
      or (v_es_docente and exists (
        select 1
        from clases c
        where (c.profesor_id = v_uid or c.ayudante_profesor_id = v_uid)
          and c.id = a.clase_id
      ))
      or (v_uid = u.id)
    )
  group by u.id, u.nombre, u.apellido_paterno, u.apellido_materno, u.numero_empleado, u.rol, u.area_division
  having count(*) filter (where a.estatus = 'falta') >= greatest(p_min_faltas, 1)
  order by faltas desc, ultima_falta desc, nombre_completo asc;
end;
$$;

-- Se dan permisos para que los usuarios autenticados puedan ejecutar la función consultar_usuarios_criticos
grant execute on function consultar_usuarios_criticos(int, int, varchar, uuid) to authenticated;


-- ------------------------------------------------------------------------------------------------------------------------------------------
-- FUNCIONES DE UTILIDAD
-- ------------------------------------------------------------------------------------------------------------------------------------------

-- Función para actualizar las clases de los usuarios cuando se realice una operación sobre ellas (dar de alta o de baja una)
create or replace function sincronizar_horario_usuario(p_usuario_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_rol text;
  v_horarios text;
  v_dias text;
begin
  if p_usuario_id is null then
    return;
  end if;

  select rol into v_rol
  from usuarios
  where id = p_usuario_id;

  -- Si no existe o es administrador, no sobreescribir sus días/horarios
  if not found or v_rol = 'administrador' then
    return;
  end if;

  -- Obtener los horarios de clase formateados para 'profesor', 'ayudante_profesor' o cualquier 'estudiante'
  select string_agg(
    clave || ' (' || dias_clase || ' ' || to_char(hora_inicio, 'HH24:MI') || '-' || to_char(hora_final, 'HH24:MI') || ')',
    ' | '
    order by clave
  )
  into v_horarios
  from clases
  where profesor_id = p_usuario_id
    or ayudante_profesor_id = p_usuario_id
    or p_usuario_id = any(estudiantes_ids);

  -- Obtener los dias obligatorios formateados para 'profesor', 'ayudante_profesor' o cualquier 'estudiante'
  select string_agg(distinct trim(dia), ',' order by trim(dia))
  into v_dias
  from clases c,
    unnest(string_to_array(c.dias_clase, ',')) as dia
  where c.profesor_id = p_usuario_id
    or c.ayudante_profesor_id = p_usuario_id
    or p_usuario_id = any(c.estudiantes_ids);

  update usuarios
  set
    clases_horarios = v_horarios,
    dias_obligatorios = v_dias
  where id = p_usuario_id;
end;
$$;

-- ------------------------------------------------------------------------------------------------------------------------------------------
-- FUNCIONES TRIGGER
-- ------------------------------------------------------------------------------------------------------------------------------------------

-- trg_sincronizar_horarios_clase: Trigger que sincroniza los horarios y días obligatorios de los usuarios afectados cuando se realiza una operación sobre la tabla 'clases'.
-- trg_before_update_usuarios: Trigger que da permisos de modificación para la tabla 'usuarios' antes de que se realice un UPDATE, asegurando que solo los campos permitidos puedan ser modificados según el rol del usuario.
-- trg_before_update_calendario: Trigger que da permisos de modificación para la tabla 'calendario' antes de que se realice un UPDATE, asegurando que solo los campos permitidos puedan ser modificados según el rol del usuario.
-- trg_before_update_clases: Trigger que da permisos de modificación para la tabla 'clases' antes de que se realice un UPDATE, asegurando que solo los campos permitidos puedan ser modificados según el rol del usuario.
-- trg_before_update_asistencia: Trigger que da permisos de modificación para la tabla 'asistencia' antes de que se realice un UPDATE, asegurando que solo los campos permitidos puedan ser modificados según el rol del usuario.
-- trg_handle_new_auth_user: Trigger que crea un nuevo registro en la tabla 'usuarios' cada vez que se inserta un nuevo usuario en 'auth.users'.
-- trg_handle_update_auth_user_email: Trigger que actualiza el email en la tabla 'usuarios' cuando este cambia en 'auth.users'.

-- Función trigger que va a disparar 'sincronizar_horario_usuario' cada vez que alguno de los campos interesados en clases se actualiza
create or replace function trg_sincronizar_horarios_clase()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid;
  v_afectados uuid[] := '{}';
begin
  -- Checamos si la operación es 'UPDATE' o 'DELETE' y recuperamos los usuarios perdidos ('old')
  if tg_op in ('UPDATE', 'DELETE') then
    if old.profesor_id is not null then
      v_afectados := array_append(v_afectados, old.profesor_id);
    end if;
    if old.ayudante_profesor_id is not null then
      v_afectados := array_append(v_afectados, old.ayudante_profesor_id);
    end if;
    v_afectados := v_afectados || coalesce(old.estudiantes_ids, '{}');
  end if;

  -- Checamos si la operación es 'INSERT' o 'UPDATE' y recuperamos los usuarios agregados ('new')
  if tg_op in ('INSERT', 'UPDATE') then
    if new.profesor_id is not null then
      v_afectados := array_append(v_afectados, new.profesor_id);
    end if;
    if new.ayudante_profesor_id is not null then
      v_afectados := array_append(v_afectados, new.ayudante_profesor_id);
    end if;
    v_afectados := v_afectados || coalesce(new.estudiantes_ids, '{}');
  end if;

  -- Recalculamos el horario para todos los usuarios afectados
  for v_uid in
    select distinct unnest(v_afectados)
  loop
    perform sincronizar_horario_usuario(v_uid);
  end loop;

  return coalesce(new, old);
end;
$$;

drop trigger if exists trg_clases_sincronizar_horarios on clases;

-- Creamos el trigger para que acceda a clases
create trigger trg_clases_sincronizar_horarios
after insert or update of profesor_id, ayudante_profesor_id, estudiantes_ids, dias_clase, hora_inicio, hora_final, clave
or delete on clases
for each row
execute function trg_sincronizar_horarios_clase();



-- Función trigger que da permisos de modificación para 'usuarios'
create or replace function trg_before_update_usuarios()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_es_admin boolean := es_admin();
begin
  -- No se debe poder cambiar id ni creado_en
  if new.id is distinct from old.id
    or new.creado_en is distinct from old.creado_en then
    raise exception 'No es posible modificar id ni creado_en para la tabla usuarios';
  end if;

  -- El email no se puede alterar directamente desde una sesión de usuario, debe actualizarse a través del trigger que sincroniza con 'auth.users'
  if auth.uid() is not null and new.email is distinct from old.email then
    raise exception 'El email no puede ser modificado directamente, debe actualizarse a través de Supabase Auth';
  end if;

  -- Si no es administrador, no puede alterar nombre, apellidos, rol ni area_division
  if not coalesce(v_es_admin, false) and auth.uid() is not null then
    if new.nombre is distinct from old.nombre
       or new.apellido_paterno is distinct from old.apellido_paterno
       or new.apellido_materno is distinct from old.apellido_materno
       or new.rol is distinct from old.rol
       or new.area_division is distinct from old.area_division then
      raise exception 'Solo un administrador puede modificar nombre, apellidos, rol o area_division';
    end if;
  end if;

  return new;
end;
$$;

drop trigger if exists trg_usuarios_before_update on usuarios;

-- Creamos el trigger para que acceda a usuarios
create trigger trg_usuarios_before_update
before update on usuarios
for each row
execute function trg_before_update_usuarios();



-- Función trigger que da permisos de modificación para 'calendario'
create or replace function trg_before_update_calendario()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_es_admin boolean := es_admin();
begin
  -- No se debe poder cambiar id ni fecha
  if new.id is distinct from old.id
     or new.fecha is distinct from old.fecha then
    raise exception 'No es posible modificar id ni fecha para la tabla calendario';
  end if;

  -- Si no es administrador, no puede alterar nada
  if (new.tipo_dia is distinct from old.tipo_dia
      or new.es_laborable is distinct from old.es_laborable)
     and not coalesce(v_es_admin, false)
     and auth.uid() is not null then
      raise exception 'Solo un administrador puede modificar la tabla calendario';
  end if;

  return new;
end;
$$;

drop trigger if exists trg_calendario_before_update on calendario;

-- Creamos el trigger para que acceda a calendario
create trigger trg_calendario_before_update
before update on calendario
for each row
execute function trg_before_update_calendario();



-- Función trigger que da permisos de modificación para 'clases'
create or replace function trg_before_update_clases()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_rol text := obtener_rol();
  v_es_admin boolean := es_admin();
  v_old_sin_uid uuid[];
  v_new_sin_uid uuid[];
begin
  -- No se debe poder cambiar id
  if new.id is distinct from old.id then
    raise exception 'No es posible modificar id para la tabla clases';
  end if;

  -- Restricciones administrador (puede cambiar todo)
  if v_uid is null or coalesce(v_es_admin, false) then
    return new;
  end if;

  -- Restricciones Profesor (puede darse de baja, asignar un ayudante y modificar estudiantes_ids)
  if v_rol = 'profesor' and old.profesor_id = v_uid then
    if new.nombre is distinct from old.nombre
    or new.clave is distinct from old.clave
    or new.dias_clase is distinct from old.dias_clase
    or new.hora_inicio is distinct from old.hora_inicio
    or new.hora_final is distinct from old.hora_final then
      raise exception 'El rol "profesor" solo puede darse de baja o modificar estudiantes_ids';
    end if;

    -- Solo puede darse de baja mas no asignar un nuevo profesor
    if new.profesor_id is distinct from old.profesor_id and new.profesor_id is not null then
      raise exception 'El rol "profesor" solo puede darse de baja mas no asignar a un nuevo profesor';
    end if;

    return new;
  end if;

  -- Restricciones ayudante profesor (puede darse de baja)
  if v_rol = 'ayudante_profesor' and old.ayudante_profesor_id = v_uid then
    if new.nombre is distinct from old.nombre
    or new.clave is distinct from old.clave
    or new.profesor_id is distinct from old.profesor_id
    or new.dias_clase is distinct from old.dias_clase
    or new.hora_inicio is distinct from old.hora_inicio
    or new.hora_final is distinct from old.hora_final
    or new.estudiantes_ids is distinct from old.estudiantes_ids then
      raise exception 'El rol "ayudante_profesor" solo puede darse de baja';
    end if;

    -- Solo puede darse de baja mas no asignar un nuevo ayudante para el profesor
    if new.ayudante_profesor_id is distinct from old.ayudante_profesor_id and new.ayudante_profesor_id is not null then
      raise exception 'El rol "ayudante_profesor" solo puede darse de baja mas no asignar a un nuevo ayudante para el profesor';
    end if;

    return new;
  end if;

  -- Restricciones estudiantes (puede inscribirse o darse de baja de una clase)
  if v_rol = 'estudiante' then
    if new.nombre is distinct from old.nombre
    or new.clave is distinct from old.clave
    or new.profesor_id is distinct from old.profesor_id
    or new.ayudante_profesor_id is distinct from old.ayudante_profesor_id
    or new.dias_clase is distinct from old.dias_clase
    or new.hora_inicio is distinct from old.hora_inicio
    or new.hora_final is distinct from old.hora_final then
      raise exception 'El rol "estudiante" solo puede inscribirse o darse de baja';
    end if;

    v_old_sin_uid := array_remove(coalesce(old.estudiantes_ids, '{}'), v_uid);
    v_new_sin_uid := array_remove(coalesce(new.estudiantes_ids, '{}'), v_uid);

    -- No se puede modificar algún otro estudiante de la lista
    if  v_old_sin_uid is distinct from v_new_sin_uid then
      raise exception 'El rol "estudiante" no puede modificar a otros estudiantes de la clase';
    end if;

    -- Solo puede haber agregado su propio v_uid (no puede mantenerse en el viejo y nuevo o no estar en ninguno de ellos)
    if (v_uid = any(coalesce(old.estudiantes_ids, '{}')) and v_uid = any(coalesce(new.estudiantes_ids, '{}')))
      or (not v_uid = any(coalesce(old.estudiantes_ids, '{}')) and not v_uid = any(coalesce(new.estudiantes_ids, '{}'))) then
      raise exception 'El rol "estudiante" solo puede darse inscribirse o darse de baja en una clase';
    end if;

    return new;
  end if;

  raise exception 'No se tienen permisos para realizar esta operación';
end;
$$;

drop trigger if exists trg_clases_before_update on clases;

-- Creamos el trigger para que acceda a clases
create trigger trg_clases_before_update
before update on clases
for each row
execute function trg_before_update_clases();



-- Función trigger que da permisos de modificación para 'asistencia'
create or replace function trg_before_update_asistencia()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_rol text := obtener_rol();
  v_es_admin boolean := es_admin();
  v_es_docente boolean := false;
begin
  -- No se permite cambiar el estatus a un estatus no establecido ('puntual', 'retardo', 'falta', 'justificacion')
  if new.estatus is null or new.estatus not in ('puntual', 'retardo', 'falta', 'justificacion') then
    raise exception 'Estatus "%" no permitido para asistencia, debe estar entre puntual, retardo, falta, justificacion', new.estatus;
  end if;

  -- Ninguna de estas columnas debe poderse modificar
  if new.id is distinct from old.id
    or new.usuario_id is distinct from old.usuario_id
    or new.clase_id is distinct from old.clase_id
    or new.fecha is distinct from old.fecha
    or new.registro_en is distinct from old.registro_en then
    raise exception 'No se permite modificar las columnas id, usuario_id, clase_id, fecha o registro_en en asistencia';
  end if;

  -- Restricciones administrador (puede cambiar todo)
  if v_uid is null or coalesce(v_es_admin, false) then
    return new;
  end if;

  -- Restricciones docente (puede cambiarlo todo siempre y cuando sea el docente de la clase)
  if v_rol in ('profesor', 'ayudante_profesor') and old.clase_id is not null then
    select exists(
      select 1
      from clases c
      where c.id = old.clase_id
        and (
            c.profesor_id = v_uid
            or c.ayudante_profesor_id = v_uid
        )
    ) into v_es_docente;

    if not v_es_docente then
      raise exception 'Solo se pueden modificar las asistencias de las clases donde se es profesor o ayudante de profesor';
    end if;

    return new;
  end if;

  -- Restricciones estudiante, profesor o ayudante para asistencia propia (solo puede cambiar su propia asistencia y marcarla como 'puntual' o 'retardo')
  if v_rol in ('estudiante', 'profesor', 'ayudante_profesor') then

    -- Verificamos que el estudiante, profesor o ayudante solo pueda modificar su propia asistencia
    if old.usuario_id is distinct from v_uid then
      raise exception 'Un estudiante, profesor o ayudante solo puede modificar su propia asistencia';
    end if;

    -- Aseguramos que no se hayan modificado las observaciones
    if new.observaciones is distinct from old.observaciones then
      raise exception 'Los estudiantes, profesores o ayudantes no pueden modificar las observaciones de su asistencia';
    end if;

    -- Verificamos que el estudiante solo pueda cambiar el estatus a 'puntual' o 'retardo'
    if new.estatus not in ('puntual', 'retardo') then
      raise exception 'Los estudiantes, profesores o ayudantes solo pueden marcar su propia asistencia como puntual o retardo';
    end if;

    return new;
  end if;

  -- Si no es ninguno de los roles no se puede modificar la asistencia
  raise exception 'No tiene permisos para modificar la asistencia';
end;
$$;

drop trigger if exists trg_asistencia_before_update on asistencia;


-- Creamos el trigger para que acceda a asistencia
create trigger trg_asistencia_before_update
before update on asistencia
for each row
execute function trg_before_update_asistencia();



-- Función trigger que crea un nuevo usuario en la tabla 'usuarios' por cada usuario autenticado
create or replace function trg_handle_new_auth_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_app_meta jsonb := coalesce(new.raw_app_meta_data, '{}'::jsonb);
  v_user_meta jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb);
  v_rol text := coalesce(nullif(trim(v_app_meta->>'rol'), ''), 'estudiante');
  v_nombre text := coalesce(
    nullif(trim(v_user_meta->>'nombre'), ''),
    nullif(trim(v_app_meta->>'nombre'), ''),
    split_part(coalesce(new.email, 'usuario'), '@', 1)
  );
  v_numero_empleado text := coalesce(
    nullif(trim(v_app_meta->>'numero_empleado'), ''), 
    'TMP-' || upper(left(replace(new.id::text, '-', ''), 10))
  );
  v_area_division text := coalesce(
    nullif(trim(v_app_meta->>'area_division'), ''),
    'Por Asignar'
  );
  v_turno text := coalesce(
    nullif(trim(v_app_meta->>'turno'), ''),
    nullif(trim(v_user_meta->>'turno'), '')
  );
begin
  if v_rol not in ('estudiante', 'profesor', 'ayudante_profesor', 'administrador') then
    v_rol := 'estudiante';
  end if;

  if v_turno not in ('matutino', 'vespertino', 'mixto') then
    v_turno := null;
  end if;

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
  )
  values (
    new.id,
    left(v_nombre, 50),
    left(nullif(trim(coalesce(v_app_meta->>'apellido_paterno', v_user_meta->>'apellido_paterno')), ''), 50),
    left(nullif(trim(coalesce(v_app_meta->>'apellido_materno', v_user_meta->>'apellido_materno')), ''), 50),
    left(v_numero_empleado, 50),
    left(coalesce(new.email, ''), 75),
    v_rol,
    null,
    v_turno,
    left(v_area_division, 100),
    null
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists trg_auth_user_created on auth.users;

-- Creamos el trigger para que cree un nuevo usuario en la tabla 'usuarios' por cada usuario autenticado
create trigger trg_auth_user_created
after insert on auth.users
for each row
execute function trg_handle_new_auth_user();



-- Función trigger para actualizar el email en usuarios cuando este cambia en auth.users
create or replace function trg_handle_update_auth_user_email()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.email is distinct from old.email then
    update usuarios
    set email = left(coalesce(new.email, ''), 75)
    where id = new.id;
  end if;
  return new;
end;
$$;

-- Creamos el trigger para que actualice el email en la tabla 'usuarios' cuando este cambie en auth.users
drop trigger if exists trg_auth_user_email_updated on auth.users;

create trigger trg_auth_user_email_updated
after update on auth.users
for each row
execute function trg_handle_update_auth_user_email();