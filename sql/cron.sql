-- Creamos un cron con tiempos en UTC y lo sincronizamos al horario de la Ciudad de México (America/Mexico_City)
create extension if not exists pg_cron;

-- Configuramos la zona horaria de pg_cron a la Ciudad de México
select cron.schedule(
  'inicializar_asistencia_docentes',
  '0 12 * * *', -- Se ejecuta todos los días a las 6:00 hora de la Ciudad de México (UTC-6)
  $cron$
  do $$
  declare
    v_fecha date := (now() at time zone 'America/Mexico_City')::date;
    v_es_laborable boolean;
  begin
    select es_laborable
    into v_es_laborable
    from public.calendario
    where fecha = v_fecha;

      if coalesce(v_es_laborable, false) then
        perform public.inicializar_asistencia_docentes(v_fecha);
      end if;
    end;
    $$
  $cron$
  );