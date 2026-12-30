-- HandyGo · chat seguro entre cliente y profesional. Se puede ejecutar más de una vez. No borra datos.
-- Orden: primero publicar la app nueva, después ejecutar esto. Requiere seguridad.sql.

-- 1. FILTRO: tapa teléfonos, mails, links, tarjetas e insultos. La app avisa antes de mandar; esto es el control final.
create or replace function privado.tapar(p text) returns text
language plpgsql immutable set search_path = '' as $$
declare t text; c text; d text; antes text;
begin
  if p is null or p = '' then return p; end if;
  t := regexp_replace(normalize(p, NFKC), '[\u200b-\u200f\u2060\ufe0f\u20e3]', '', 'g');
  antes := t;
  t := regexp_replace(t, '(\d)[oO](?=\d)', '\10', 'g');
  if t <> antes then antes := t; end if;
  t := regexp_replace(t, '[[:alnum:]._+-]+\s*(@|\(at\)|\marroba\M)\s*[[:alnum:]-]+(\s*(\.|\mpunto\M)\s*[[:alpha:]]{2,})*', '[contacto oculto]', 'gi');
  t := regexp_replace(t, '(^|\s)@[[:alnum:]._]{3,}', '\1[contacto oculto]', 'g');
  t := regexp_replace(t, '(https?://|www\.)\S+|\m[[:alnum:]-]+\.(com|net|org|link|ly|me|io)(\.[a-z]{2})?(/\S*)?(?![[:alnum:]])', '[link oculto]', 'gi');
  for c in select m[1] from regexp_matches(t, '(\+?\(?\d[\d\s().,_*·-]{5,}\d)', 'g') m loop
    d := regexp_replace(c, '\m\d{1,4}[-.]\d{1,2}[-.]\d{1,4}\M|\m\d{1,3}\.\d{3}\M(?!\.?\d)', ' x ', 'g');
    d := regexp_replace(d, '\D', '', 'g');
    if length(d) >= 8 and length(d) <> 22 then t := replace(t, c, '[número oculto]'); end if;
  end loop;
  -- dictado con palabras: "once cincuenta y cinco..." (hacen falta al menos 3 palabras, así no confunde listas de precios)
  for c in select m[1] from regexp_matches(t, '((?:\m(?:cero|uno|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce|trece|catorce|quince|veinte|treinta|cuarenta|cincuenta|sesenta|setenta|ochenta|noventa|\d{1,4})\M[\s,.-]*(?:\my\M\s*)?){6,})', 'gi') m loop
    if (select count(*) from regexp_matches(c, '[[:alpha:]]{3,}', 'g')) >= 3 then t := replace(t, c, '[número oculto] '); end if;
  end loop;
  t := regexp_replace(t, '\m(hij[oa]s? de (re ?mil )?puta|hdp|la concha de (tu|su)|put[oa]s? de mierda|negr[oa]s? de mierda|sorete|mog[oó]lic[oa]|te voy a (matar|cagar a|romper la)|s[eé] d[oó]nde viv[ií]s)\M', '•••', 'gi');
  return case when t = antes then p else t end;
end $$;

create or replace function privado.tapar_json(j jsonb) returns jsonb
language sql immutable set search_path = '' as $$
  select case jsonb_typeof(j)
    when 'string' then to_jsonb(privado.tapar(j #>> '{}'))
    when 'array' then (select coalesce(jsonb_agg(privado.tapar_json(e.value) order by e.ordinality), '[]'::jsonb) from jsonb_array_elements(j) with ordinality e)
    when 'object' then (select coalesce(jsonb_object_agg(e.key, privado.tapar_json(e.value)), '{}'::jsonb) from jsonb_each(j) e)
    else j end
$$;

-- 2. DENUNCIAS, BLOQUEOS Y PAUSAS
create table if not exists privado.denuncias (
  de uuid not null references auth.users(id) on delete cascade, contra uuid not null references auth.users(id) on delete cascade,
  job_id text not null, motivo text not null, texto text, created_at timestamptz not null default now(), primary key (de, contra, job_id));
create index if not exists denuncias_contra on privado.denuncias (contra, created_at);
create table if not exists privado.bloqueos (
  de uuid not null references auth.users(id) on delete cascade, contra uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(), primary key (de, contra));
create table if not exists privado.pausadas (uid uuid primary key references auth.users(id) on delete cascade, motivo text, created_at timestamptz not null default now());
alter table privado.denuncias enable row level security; alter table privado.bloqueos enable row level security; alter table privado.pausadas enable row level security;
revoke all on privado.denuncias, privado.bloqueos, privado.pausadas from public, anon, authenticated;

create or replace function privado.otra_parte(p_job text) returns uuid
language sql stable security definer set search_path = '' as $$
  select case when j.uid = auth.uid() and j.prov ~ '^[0-9a-f]{8}-[0-9a-f-]{27}$' then j.prov::uuid when j.prov = auth.uid()::text then j.uid end
    from public.jobs j where j.id = p_job and j.demo_prov is null
$$;

-- Tres personas distintas, con un trabajo aceptado de por medio y cuentas de más de 3 días, pausan la cuenta sola
create or replace function public.denunciar(p_job text, p_motivo text, p_texto text default null) returns void
language plpgsql security definer set search_path = '' as $$
declare yo uuid := auth.uid(); otro uuid := privado.otra_parte(p_job);
begin
  if yo is null or otro is null then raise exception 'sin_permiso'; end if;
  if p_motivo not in ('adelanto', 'maltrato', 'por_afuera', 'no_vino', 'otro') then raise exception 'motivo_invalido'; end if;
  insert into privado.denuncias (de, contra, job_id, motivo, texto) values (yo, otro, p_job, p_motivo, left(p_texto, 500))
    on conflict (de, contra, job_id) do update set motivo = excluded.motivo, texto = excluded.texto;
  if (select count(distinct d.de) from privado.denuncias d join auth.users u on u.id = d.de
       where d.contra = otro and d.created_at > now() - interval '90 days' and u.created_at < now() - interval '3 days') >= 3 then
    insert into privado.pausadas (uid, motivo) values (otro, 'denuncias') on conflict (uid) do nothing;
  end if;
end $$;

create or replace function public.bloquear(p_otro uuid, p_si boolean default true) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null or p_otro = auth.uid() then raise exception 'sin_permiso'; end if;
  if p_si then
    if not exists (select 1 from public.jobs where (uid = auth.uid() and prov = p_otro::text) or (uid = p_otro and prov = auth.uid()::text)) then raise exception 'sin_permiso'; end if;
    insert into privado.bloqueos (de, contra) values (auth.uid(), p_otro) on conflict do nothing;
  else delete from privado.bloqueos where de = auth.uid() and contra = p_otro; end if;
end $$;

create or replace function public.mi_seguridad() returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('pausada', exists (select 1 from privado.pausadas where uid = auth.uid()),
    'bloqueos', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'nombre', p.data->>'nombre')), '[]'::jsonb) from privado.bloqueos b join public.profiles p on p.id = b.contra where b.de = auth.uid()))
$$;

-- 3. PEDIDOS: mensajes solo se agregan (nadie reescribe ni firma por el otro), con filtro, bloqueos y pausas
create or replace function privado.filtrar_pedido() returns trigger
language plpgsql security definer set search_path = '' as $$
declare yo uuid := auth.uid(); k text; viejos jsonb; nuevos jsonb; m jsonb; rol text; otro uuid; real boolean; n integer; o jsonb; tail jsonb := '[]'::jsonb; previo text := ''; i integer; bloq boolean := false;
begin
  if yo is null or new.demo_prov is not null then return new; end if;

  if tg_op = 'INSERT' then
    if exists (select 1 from privado.pausadas where uid = yo) then raise exception 'cuenta_pausada'; end if;
    new.data := new.data || '{"msgs": []}'::jsonb;
  end if;
  foreach k in array array['un', 'zona', 'caso', 'desc', 'intentos', 'diag', 'f', 'resp', 'when'] loop
    if new.data ? k and (tg_op = 'INSERT' or new.data->k is distinct from old.data->k) then new.data := jsonb_set(new.data, array[k], privado.tapar_json(new.data->k)); end if;
  end loop;
  if tg_op = 'INSERT' then return new; end if;

  -- presupuestos nuevos
  viejos := coalesce(old.data->'offers', '[]'::jsonb); nuevos := coalesce(new.data->'offers', '[]'::jsonb); n := jsonb_array_length(viejos);
  if jsonb_array_length(nuevos) > n and old.uid is distinct from yo then
    if exists (select 1 from privado.pausadas where uid = yo) then raise exception 'cuenta_pausada'; end if;
    if exists (select 1 from privado.bloqueos where (de = old.uid and contra = yo) or (de = yo and contra = old.uid)) then raise exception 'bloqueado'; end if;
    for i in n .. jsonb_array_length(nuevos) - 1 loop
      o := nuevos->i;
      if jsonb_typeof(o->'precio') is distinct from 'number' then raise exception 'presupuesto_invalido'; end if;
      viejos := viejos || jsonb_build_array(jsonb_build_object('pid', o->'pid', 'precio', o->'precio', 'when', left(privado.tapar(o->>'when'), 60), 'msg', left(privado.tapar(o->>'msg'), 500),
        'inc', privado.tapar_json(coalesce(o->'inc', '[]'::jsonb)),
        'slots', (select coalesce(jsonb_agg(s), '[]'::jsonb) from jsonb_array_elements_text(case when jsonb_typeof(o->'slots') = 'array' then o->'slots' else '[]'::jsonb end) s where s ~ '^\d{4}-\d{2}-\d{2}\|[a-e]$')));
    end loop;
    new.data := jsonb_set(new.data, '{offers}', viejos);
  end if;

  -- mensajes nuevos
  viejos := coalesce(old.data->'msgs', '[]'::jsonb); nuevos := coalesce(new.data->'msgs', '[]'::jsonb); n := jsonb_array_length(viejos);
  if nuevos is distinct from viejos then
    rol := case when old.uid = yo then 'u' else 'p' end;
    real := coalesce(new.prov, '') ~ '^[0-9a-f]{8}-[0-9a-f-]{27}$';
    otro := case when old.uid = yo then case when real then new.prov::uuid end else old.uid end;
    bloq := otro is not null and exists (select 1 from privado.bloqueos where (de = otro and contra = yo) or (de = yo and contra = otro));
    -- últimos mensajes propios que son solo números, para detectar un teléfono mandado de a partes
    for i in reverse n - 1 .. greatest(n - 4, 0) loop
      m := viejos->i; exit when m->>'f' is distinct from rol or m->>'t' !~ '^[\d\s().+-]+$'; previo := (m->>'t') || previo;
    end loop;
    for i in n .. jsonb_array_length(nuevos) - 1 loop
      m := nuevos->i; continue when jsonb_typeof(m) <> 'object' or coalesce(m->>'t', '') = '';
      if m->>'f' = 's' then tail := tail || jsonb_build_array(jsonb_build_object('f', 's', 't', left(privado.tapar(m->>'t'), 160))); continue; end if;
      if real and m->>'f' is distinct from rol then continue; end if;
      if bloq then raise exception 'bloqueado'; end if;
      if exists (select 1 from privado.pausadas where uid = yo) then raise exception 'cuenta_pausada'; end if;
      if m->>'t' ~ '^[\d\s().+-]+$' then previo := previo || (m->>'t'); else previo := ''; end if;
      tail := tail || jsonb_build_array(jsonb_build_object('f', m->>'f', 't', case when length(regexp_replace(previo, '\D', '', 'g')) >= 8 then '[número oculto]' else left(privado.tapar(m->>'t'), 2000) end));
    end loop;
    new.data := jsonb_set(new.data, '{msgs}', viejos || tail);
  end if;
  return new;
end $$;
drop trigger if exists filtrar_pedido on public.jobs;
create trigger filtrar_pedido before insert or update on public.jobs for each row execute function privado.filtrar_pedido();

-- 4. PERFILES: tampoco se publican contactos en la presentación, las fotos o las reseñas
create or replace function privado.filtrar_perfil() returns trigger
language plpgsql security definer set search_path = '' as $$
declare k text;
begin
  foreach k in array array['nombre', 'zona', 'bio', 'hor', 'radio', 'esp', 'portTxt'] loop
    if new.data ? k and (tg_op = 'INSERT' or new.data->k is distinct from old.data->k) then new.data := jsonb_set(new.data, array[k], privado.tapar_json(new.data->k)); end if;
  end loop;
  if jsonb_typeof(new.data->'rev') = 'array' and (tg_op = 'INSERT' or new.data->'rev' is distinct from old.data->'rev') then
    new.data := jsonb_set(new.data, '{rev}', privado.tapar_json(new.data->'rev'));
  end if;
  return new;
end $$;
drop trigger if exists filtrar_perfil on public.profiles;
create trigger filtrar_perfil before insert or update on public.profiles for each row execute function privado.filtrar_perfil();

-- El celular ya no se le muestra a nadie; la dirección sí, al profesional con el trabajo aceptado
create or replace function public.perfiles_visibles(p_ids uuid[] default null)
returns table (id uuid, tipo text, data jsonb)
language sql stable security definer set search_path = '' as $$
  select p.id, p.tipo,
    (select coalesce(jsonb_object_agg(e.key, e.value), '{}'::jsonb) from jsonb_each(p.data) e
      where e.key in ('nombre', 'foto', 'zona')
         or (p.tipo = 'p' and e.key in ('rubro', 'mat', 'anios', 'bio', 'esp', 'hor', 'agenda', 'port', 'portTxt', 'rev', 'vis', 'visDesc', 'min', 'radio', 'on', 'plus', 'verif'))
         or (r.activo and p.tipo = 'u' and e.key = 'dir'))
  from public.profiles p
  cross join lateral (
    select coalesce(bool_or(true), false) as alguno, coalesce(bool_or(j.estado in ('aceptado', 'finalizado')), false) as activo
      from public.jobs j
     where (j.uid = p.id and j.prov = auth.uid()::text) or (j.uid = auth.uid() and j.prov = p.id::text)) r
  where auth.uid() is not null and p.id <> auth.uid()
    and (r.alguno or (p.tipo = 'p' and not exists (select 1 from privado.pausadas x where x.uid = p.id)))
    and (p_ids is null or p.id = any (p_ids))
  limit 1000
$$;

revoke all on function privado.tapar(text), privado.tapar_json(jsonb), privado.otra_parte(text), privado.filtrar_pedido(), privado.filtrar_perfil() from public, anon, authenticated;
revoke all on function public.denunciar(text, text, text), public.bloquear(uuid, boolean), public.mi_seguridad(), public.perfiles_visibles(uuid[]) from public, anon;
grant execute on function public.denunciar(text, text, text), public.bloquear(uuid, boolean), public.mi_seguridad(), public.perfiles_visibles(uuid[]) to authenticated;
