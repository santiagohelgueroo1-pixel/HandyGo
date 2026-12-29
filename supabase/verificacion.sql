-- HandyGo · verificación automática de identidad.
-- Se puede ejecutar más de una vez. No borra ni cambia datos existentes.
-- Las funciones verif_* solo responden al servidor (usan la misma clave LOGIN_SECRET que el ingreso).

create schema if not exists privado;

create table if not exists privado.verificaciones (
  id uuid primary key default gen_random_uuid(),
  uid uuid not null references auth.users(id) on delete cascade,
  session_id text unique,
  estado text not null default 'pendiente' check (estado in ('pendiente', 'ok', 'rechazada')),
  motivo text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists verificaciones_uid on privado.verificaciones (uid, created_at desc);

-- Un documento = una cuenta. Se guarda una huella irreversible, nunca el número de DNI.
create table if not exists privado.identidades (
  uid uuid primary key references auth.users(id) on delete cascade,
  dni_hash text not null unique,
  created_at timestamptz not null default now()
);
alter table privado.verificaciones enable row level security;
alter table privado.identidades enable row level security;
revoke all on privado.verificaciones, privado.identidades from public, anon, authenticated;

create or replace function privado.exigir_secreto(p_secreto text) returns void
language plpgsql stable security definer set search_path = '' as $$
begin
  if not exists (select 1 from privado.config where clave = 'login' and valor = p_secreto) then
    raise exception 'no_autorizado';
  end if;
end $$;
revoke all on function privado.exigir_secreto(text) from public, anon, authenticated;

-- Reserva un intento (cada verificación cuesta plata: máximo 3 por día por cuenta)
create or replace function public.verif_reservar(p_secreto text, p_uid uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare perfil public.profiles; nuevo uuid;
begin
  perform privado.exigir_secreto(p_secreto);
  select * into perfil from public.profiles where id = p_uid for update;
  if perfil.id is null or perfil.tipo <> 'p' then return jsonb_build_object('error', 'no_profesional'); end if;
  if perfil.data #>> '{verif,e}' = 'ok' then return jsonb_build_object('error', 'ya_verificado'); end if;
  if (select count(*) from privado.verificaciones where uid = p_uid and created_at > now() - interval '1 day') >= 3 then
    return jsonb_build_object('error', 'limite');
  end if;
  insert into privado.verificaciones (uid) values (p_uid) returning id into nuevo;
  return jsonb_build_object('id', nuevo);
end $$;

create or replace function public.verif_sesion(p_secreto text, p_id uuid, p_session text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform privado.exigir_secreto(p_secreto);
  update privado.verificaciones set session_id = p_session, updated_at = now() where id = p_id and session_id is null;
  if not found then raise exception 'reserva_invalida'; end if;
end $$;

-- Datos de una sesión, o de la última de una cuenta
create or replace function public.verif_info(p_secreto text, p_session text default null, p_uid uuid default null) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare r jsonb;
begin
  perform privado.exigir_secreto(p_secreto);
  select jsonb_build_object('session', v.session_id, 'estado', v.estado, 'motivo', v.motivo, 'nombre', p.data->>'nombre') into r
    from privado.verificaciones v join public.profiles p on p.id = v.uid
   where v.session_id is not null and (v.session_id = p_session or (p_session is null and v.uid = p_uid))
   order by v.created_at desc limit 1;
  return r;
end $$;

-- Guarda el resultado final. p_nombre es el nombre del perfil que se comparó con el documento.
create or replace function public.verif_resolver(p_secreto text, p_session text, p_ok boolean, p_motivo text, p_dni_hash text, p_nombre text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v privado.verificaciones; perfil public.profiles; ok boolean := coalesce(p_ok, false); razon text := p_motivo;
begin
  perform privado.exigir_secreto(p_secreto);
  select * into v from privado.verificaciones where session_id = p_session;
  if v.id is null then return null; end if;
  select * into perfil from public.profiles where id = v.uid for update;
  select * into v from privado.verificaciones where session_id = p_session for update;
  if v.estado <> 'pendiente' then return jsonb_build_object('estado', v.estado, 'motivo', v.motivo); end if;

  if ok and coalesce(p_dni_hash, '') = '' then ok := false; razon := 'sin_documento'; end if;
  if ok and perfil.data->>'nombre' is distinct from p_nombre then ok := false; razon := 'nombre_distinto'; end if;
  if ok then
    begin
      insert into privado.identidades (uid, dni_hash) values (v.uid, p_dni_hash)
        on conflict (uid) do update set dni_hash = excluded.dni_hash;
    exception when unique_violation then ok := false; razon := 'documento_repetido';
    end;
  end if;

  razon := case when ok then null else coalesce(razon, 'rechazada') end;
  update privado.verificaciones x set estado = case when ok then 'ok' else 'rechazada' end, motivo = razon, updated_at = now() where x.id = v.id;
  if ok then
    perform set_config('handygo.verif', 'on', true);
    update public.profiles set data = data || jsonb_build_object('verif', jsonb_build_object('e', 'ok', 'at', now())) where id = v.uid;
    perform set_config('handygo.verif', '', true);
  end if;
  return jsonb_build_object('estado', case when ok then 'ok' else 'rechazada' end, 'motivo', razon);
end $$;

-- Nadie puede ponerse la verificación a mano, ni cambiarse el nombre después de verificarse
create or replace function privado.cuidar_verif() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if coalesce(current_setting('handygo.verif', true), '') = 'on' then return new; end if;
  new.data := new.data - 'verif';
  if tg_op = 'UPDATE' and old.data ? 'verif' then
    new.data := new.data || jsonb_build_object('verif', old.data->'verif', 'nombre', old.data->'nombre');
  end if;
  return new;
end $$;
drop trigger if exists cuidar_verif on public.profiles;
create trigger cuidar_verif before insert or update on public.profiles for each row execute function privado.cuidar_verif();

-- Cuando se active (ver LEEME), solo los profesionales verificados pueden mandar presupuestos
insert into privado.config (clave, valor) select 'exigir_verificacion', 'no'
  where not exists (select 1 from privado.config where clave = 'exigir_verificacion');
create or replace function privado.exigir_verif() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if exists (select 1 from privado.config where clave = 'exigir_verificacion' and valor = 'si')
     and new.demo_prov is null and new.uid is distinct from auth.uid()
     and jsonb_array_length(coalesce(new.data->'offers', '[]'::jsonb)) > jsonb_array_length(coalesce(old.data->'offers', '[]'::jsonb))
     and not exists (select 1 from public.profiles where id = auth.uid() and data #>> '{verif,e}' = 'ok') then
    raise exception 'falta_verificar';
  end if;
  return new;
end $$;
drop trigger if exists exigir_verif on public.jobs;
create trigger exigir_verif before update on public.jobs for each row execute function privado.exigir_verif();
revoke all on function privado.cuidar_verif(), privado.exigir_verif() from public, anon, authenticated;

revoke all on function public.verif_reservar(text, uuid), public.verif_sesion(text, uuid, text), public.verif_info(text, text, uuid),
  public.verif_resolver(text, text, boolean, text, text, text) from public, authenticated;
grant execute on function public.verif_reservar(text, uuid), public.verif_sesion(text, uuid, text), public.verif_info(text, text, uuid),
  public.verif_resolver(text, text, boolean, text, text, text) to anon;
