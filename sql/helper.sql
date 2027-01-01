-- Creamos la extensión ed unaccent para poder utilizar la función unaccent en las consultas
create extension if not exists unaccent schema public;

-- Función simplificada para verificar rol 'administrador'
create or replace function es_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from usuarios
    where id = auth.uid()
      and rol = 'administrador'
  );
$$;

-- Función para obtener el rol del usuario
create or replace function obtener_rol()
returns text
language sql
stable
security definer
set search_path = public
as $$
  select rol
  from usuarios
  where id = auth.uid();
$$;

-- Función para normalizar los dias de clase
create or replace function normalizar_dias_clase(p_dias text)
returns text
language plpgsql
immutable
as $$
declare
  v_raw text := nullif(trim(coalesce(p_dias, '')), '');
  v_palabras text[];
  v_palabra text;
  v_formateado text;
  v_set text[] := '{}';
  v_orden text[] := array['Lun', 'Mar', 'Mie', 'Jue', 'Vie', 'Sáb', 'Dom'];
  v_resultado text;
begin
  -- Verificamos que se haya proporcionado un valor válido para los días de clase
  if v_raw is null then
    raise exception 'No se puede proporcionar días de clase vacíos';
  end if;

  -- Inicializamos el conjunto de días normalizados y el orden predefinido
  v_palabras := string_to_array(v_raw, ',');

  -- Recorremos cada palabra para normalizarla y agregarla al conjunto de días
  foreach v_palabra in array v_palabras loop
    -- Eliminamos acentos, espacios y convertimos a minúsculas para la comparación inicial
    v_formateado := left(lower(trim(unaccent(v_palabra))), 3);

    -- Normalizamos la palabra a su forma abreviada con la primera letra en mayúscula
    v_formateado := case v_formateado
      when 'lun' then 'Lun'
      when 'mar' then 'Mar'
      when 'mie' then 'Mie'
      when 'jue' then 'Jue'
      when 'vie' then 'Vie'
      when 'sab' then 'Sab'
      when 'dom' then 'Dom'
      else null
    end;

    -- Verificamos si la palabra ya fue agregada al conjunto de días normalizados
    if v_formateado is null then
      raise exception 'Día de clase inválido: %', v_palabra;
    end if;

    -- Agregamos la palabra al conjunto si no estaba previamente incluida
    if not (v_formateado = any(v_set)) then
      v_set := array_append(v_set, v_formateado);
    end if;
  end loop;

  -- Ordenamos y concatenamos los días normalizados según el orden predefinido
  select string_agg(d, ',' order by array_position(v_orden, d))
  into v_resultado
  from unnest(v_set) as d;

  return v_resultado;
end;
$$;