-- Habilitamos RLS para todas las tablas involucradas en el sistema de usuarios, calendario, clases y asistencia
alter table usuarios enable row level security;
alter table calendario enable row level security;
alter table clases enable row level security;
alter table asistencia enable row level security;

-- Impedimos que se hagan escrituras directamente desde el cliente (se hacen con las funciones rpc)
revoke insert, update, delete on usuarios from anon, authenticated;
revoke insert, update, delete on calendario from anon, authenticated;
revoke insert, update, delete on clases from anon, authenticated;
revoke insert, update, delete on asistencia from anon, authenticated;

-- Damos permiso de lectura a los usuarios autenticados para todas las tablas mediante las políticas definidas
grant select on usuarios, calendario, clases, asistencia to authenticated;

-- ----------------------------------------------------------------------------------
-- USUARIOS
-- ----------------------------------------------------------------------------------

-- Todos pueden ver su perfil y el administrador puede verlos todos
create policy "usuarios_select"
on usuarios for select
to authenticated
using (auth.uid() = id or es_admin());
    

-- ----------------------------------------------------------------------------------
-- CALENDARIO
-- ----------------------------------------------------------------------------------

-- Todos los usuarios pueden ver el calendario
create policy "calendario_select"
on calendario for select
to authenticated
using (true);

-- ----------------------------------------------------------------------------------
-- CLASES
-- ----------------------------------------------------------------------------------

-- Todos los usuarios pueden ver las clases
create policy "clases_select"
on clases for select
to authenticated
using (true);

-- ----------------------------------------------------------------------------------
-- ASISTENCIA
-- ----------------------------------------------------------------------------------

-- Todos los usuarios pueden ver sus asistencias, si son 'profesor' o 'ayudante_profesor' pueden ver todas las de sus clases, si son admin pueden ver todas las asistencias
create policy "asistencia_select"
on asistencia for select
to authenticated
using (
  auth.uid() = usuario_id
  or (
    obtener_rol() in ('profesor', 'ayudante_profesor')
    and exists (
      select 1
      from clases
      where id = asistencia.clase_id
      and (
        profesor_id = auth.uid() 
        or ayudante_profesor_id = auth.uid()
      )
    )
  )
  or es_admin()
);