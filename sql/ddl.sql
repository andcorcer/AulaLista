-- Tabla Usuarios (con supabase auth)
create table usuarios (
  id uuid primary key references auth.users(id) on delete cascade,
  nombre varchar(50) not null,
  apellido_paterno varchar(50) default null,
  apellido_materno varchar(50) default null,
  numero_empleado varchar(50) not null unique,
  email varchar(75) not null unique,
  rol varchar(20) not null default 'estudiante'
    check (rol in ('administrador', 'profesor', 'ayudante_profesor', 'estudiante')),
  dias_obligatorios text,
  turno varchar(20) 
    check (turno in ('matutino', 'vespertino', 'mixto') or turno is null),
  area_division varchar(100) not null,
  clases_horarios text,
  creado_en timestamptz not null default now()
);

-- Tabla del Calendario
create table calendario (
  id uuid primary key default gen_random_uuid(),
  fecha date not null unique,
  es_laborable boolean not null default true,
  tipo_dia varchar(20) not null default 'laborable'
    check (tipo_dia in ('laborable', 'no_laborable', 'inhabil', 'vacaciones'))
);

-- Tabla Clases
create table clases (
  id uuid primary key default gen_random_uuid(),
  profesor_id uuid references usuarios(id) on delete set null,
  ayudante_profesor_id uuid references usuarios(id) on delete set null,
  clave varchar(20) not null unique, -- Código que indica la materia y la clase en particular
  nombre varchar(50) not null,
  dias_clase text not null,
  hora_inicio time not null,
  hora_final time not null,
  estudiantes_ids uuid[] default '{}'
);

-- Tabla de Asistencias
create table asistencia (
  id uuid primary key default gen_random_uuid(),
  usuario_id uuid not null references usuarios(id) on delete cascade,
  clase_id uuid references clases(id) on delete cascade,
  fecha date not null,
  estatus varchar(20) not null
    check (estatus in ('puntual', 'retardo', 'falta', 'justificacion')),
  observaciones text,
  constraint unica_asistencia_usuario_fecha unique nulls not distinct (usuario_id, clase_id, fecha), -- Un único registro por usuario
  registro_en timestamptz not null default now()
);

-- Indices para recuperar datos de manera rapida
create index idx_asistencia_fecha on asistencia(fecha); -- Se van a separar por usuarios en el front end
create index idx_asistencia_usuario_fecha on asistencia(usuario_id, fecha);
create index idx_clases_profesor on clases(profesor_id);
create index idx_usuarios_area on usuarios(area_division);