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