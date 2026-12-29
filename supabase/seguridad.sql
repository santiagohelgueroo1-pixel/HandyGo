-- HandyGo · refuerzos de seguridad. Se puede ejecutar más de una vez. No borra datos.
-- Orden: primero publicar la app nueva y después ejecutar esto (la app nueva funciona con y sin estos cambios).

create schema if not exists privado;

-- 1. PERFILES: cada cuenta lee completo solo el suyo. Los demás se piden con perfiles_visibles, que no incluye mail
--    ni usuario; el celular y la dirección solo aparecen entre las dos partes de un trabajo aceptado.
drop policy if exists "perfil propio o prestadores" on public.profiles;
drop policy if exists "perfil propio" on public.profiles;
create policy "perfil propio" on public.profiles for select to authenticated using (id = (select auth.uid()));

create or replace function public.perfiles_visibles(p_ids uuid[] default null)
returns table (id uuid, tipo text, data jsonb)
language sql stable security definer set search_path = '' as $$
  select p.id, p.tipo,
    (select coalesce(jsonb_object_agg(e.key, e.value), '{}'::jsonb) from jsonb_each(p.data) e
      where e.key in ('nombre', 'foto', 'zona')
         or (p.tipo = 'p' and e.key in ('rubro', 'mat', 'anios', 'bio', 'esp', 'hor', 'agenda', 'port', 'portTxt', 'rev', 'vis', 'visDesc', 'min', 'radio', 'on', 'plus', 'verif'))
         or (r.activo and e.key in ('tel', 'dir')))
  from public.profiles p
  cross join lateral (
    select coalesce(bool_or(true), false) as alguno, coalesce(bool_or(j.estado in ('aceptado', 'finalizado')), false) as activo
      from public.jobs j
     where (j.uid = p.id and j.prov = auth.uid()::text) or (j.uid = auth.uid() and j.prov = p.id::text)) r
  where auth.uid() is not null and p.id <> auth.uid()
    and (p.tipo = 'p' or r.alguno)
    and (p_ids is null or p.id = any (p_ids))
  limit 1000
$$;
revoke all on function public.perfiles_visibles(uuid[]) from public, anon;
grant execute on function public.perfiles_visibles(uuid[]) to authenticated;

-- 2. HANDYGO+: nadie se lo puede activar. Lo va a prender el cobro, con set_config('handygo.plan', 'on', true).
create or replace function privado.cuidar_plan() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if coalesce(current_setting('handygo.plan', true), '') = 'on' then return new; end if;
  if tg_op = 'INSERT' then
    new.data := new.data - 'plus' - 'plusDesde';
    if not exists (select 1 from auth.users u where u.id = new.id and u.email in ('daniel.demo@handygo.app', 'graciela.demo@handygo.app')) and new.data ? 'rev' then
      new.data := new.data || '{"rev": []}'::jsonb;
    end if;
  elsif new.data->'plus' is distinct from old.data->'plus' and coalesce(new.data->'plus', 'false'::jsonb) not in ('false'::jsonb, 'null'::jsonb) then
    new.data := new.data - 'plus' - 'plusDesde';
    if old.data ? 'plus' then new.data := new.data || jsonb_build_object('plus', old.data->'plus'); end if;
  end if;
  return new;
end $$;
drop trigger if exists cuidar_plan on public.profiles;
create trigger cuidar_plan before insert or update on public.profiles for each row execute function privado.cuidar_plan();

-- 3. CONSULTAS: no se compran sin pagar
revoke all on function public.buy_credits(integer) from public, anon, authenticated;

-- 4. PEDIDOS: no se pueden crear ya asignados, ni cambiar el profesional o el precio acordado
create or replace function privado.cuidar_pedido() returns trigger
language plpgsql security definer set search_path = '' as $$
declare oferta jsonb;
begin
  if auth.uid() is null then return new; end if;
  if tg_op = 'INSERT' then
    if new.id !~ '^[a-z0-9-]{4,40}$' then raise exception 'pedido_invalido'; end if;
    if new.demo_prov is null then
      new.data := (new.data - 'prov' - 'precio' - 'turno' - 'etapa' - 'hist' - 'fin' - 'review' - 'provBorrado')
        || jsonb_build_object('id', new.id, 'uid', new.uid, 'estado', 'nuevo', 'offers', '[]'::jsonb);
      new.estado := 'nuevo';
    end if;
  else
    new.id := old.id; new.uid := old.uid; new.demo_prov := old.demo_prov;
  end if;

  if new.demo_prov is not null then
    -- los pedidos de ejemplo solo existen para quien los creó
    if coalesce(new.prov, new.demo_prov) <> new.demo_prov or coalesce(new.data->>'prov', new.demo_prov) <> new.demo_prov then raise exception 'prestador_invalido'; end if;
    return new;
  end if;
  if tg_op = 'INSERT' then return new; end if;

  if old.prov is not null then
    new.prov := old.prov;
    new.data := new.data || jsonb_build_object('prov', old.prov, 'precio', old.data->'precio');
    if old.estado in ('cancelado', 'finalizado') then
      new.estado := old.estado; new.data := new.data || jsonb_build_object('estado', old.estado);
    elsif new.estado = 'nuevo' then raise exception 'estado_invalido';
    end if;
  elsif new.prov is not null then
    select x into oferta from jsonb_array_elements(coalesce(old.data->'offers', '[]'::jsonb)) x where x->>'pid' = new.prov limit 1;
    if oferta is null then raise exception 'prestador_invalido'; end if;
    new.data := new.data || jsonb_build_object('precio', oferta->'precio');
  elsif new.estado in ('aceptado', 'finalizado') then raise exception 'estado_invalido';
  end if;
  return new;
end $$;
drop trigger if exists cuidar_pedido on public.jobs;
create trigger cuidar_pedido before insert or update on public.jobs for each row execute function privado.cuidar_pedido();

-- 5. RESEÑAS: los pedidos de ejemplo solo dan reseñas a las cuentas de demostración, y la firma sale de la cuenta
create or replace function public.add_review(p_prov uuid, p_rev jsonb, p_job text default null) returns void
language plpgsql security definer set search_path = '' as $$
declare me uuid := auth.uid(); jid text; es_demo boolean; firma text;
begin
  if me is null then raise exception 'sin_sesion'; end if;
  select j.id, j.demo_prov is not null into jid, es_demo from public.jobs j
   where (p_job is null or j.id = p_job)
     and ((j.uid = me and j.prov = p_prov::text and j.estado = 'finalizado') or (j.demo_prov = me::text and p_prov = me))
     and not exists (select 1 from public.resenas_hechas r where r.job_id = j.id)
   order by j.updated_at desc limit 1;
  if jid is null then raise exception 'Solo podés reseñar un trabajo terminado, una vez'; end if;
  if es_demo then
    if not exists (select 1 from auth.users where id = me and email in ('daniel.demo@handygo.app', 'graciela.demo@handygo.app')) then return; end if;
    if (select count(*) from public.resenas_hechas where prov = me and demo) >= 5 then return; end if;
    firma := coalesce(p_rev->>'from', '');
  else
    select split_part(coalesce(data->>'nombre', ''), ' ', 1) into firma from public.profiles where id = me;
  end if;
  insert into public.resenas_hechas (job_id, uid, prov, demo) values (jid, me, p_prov, es_demo);
  update public.profiles set data = jsonb_set(data, '{rev}', coalesce(data->'rev', '[]'::jsonb) || jsonb_build_array(jsonb_build_object(
      's', greatest(1, least(5, coalesce((p_rev->>'s')::numeric::int, 5))), 'from', left(firma, 40), 'c', left(coalesce(p_rev->>'c', ''), 400))))
   where id = p_prov and tipo = 'p';
end $$;

-- 6. FOTOS: solo imágenes y con tamaño máximo. Nadie puede listar las fotos de otras cuentas (verlas por su dirección sigue andando).
update storage.buckets set file_size_limit = 5242880, allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp'] where id in ('fotos', 'piezas');
drop policy if exists "ver fotos" on storage.objects;
drop policy if exists "ver fotos propias" on storage.objects;
create policy "ver fotos propias" on storage.objects for select to authenticated
  using (bucket_id = 'fotos' and (storage.foldername(name))[1] = (select auth.uid())::text);

-- 7. INGRESO: límite de intentos compartido por todos los servidores
create table if not exists privado.login_intentos (clave text primary key, desde timestamptz not null default now(), n integer not null default 0);
alter table privado.login_intentos enable row level security;
revoke all on privado.login_intentos from public, anon, authenticated;
create or replace function public.login_permitido(p_secreto text, p_cuenta text, p_ip text) returns boolean
language plpgsql security definer set search_path = '' as $$
declare a integer; b integer;
begin
  if not exists (select 1 from privado.config where clave = 'login' and valor = p_secreto) then raise exception 'no_autorizado'; end if;
  delete from privado.login_intentos where desde < now() - interval '1 day';
  insert into privado.login_intentos as t (clave, n) values ('c:' || left(p_cuenta, 80), 1) on conflict (clave) do update
    set n = case when t.desde < now() - interval '15 minutes' then 1 else t.n + 1 end, desde = case when t.desde < now() - interval '15 minutes' then now() else t.desde end returning n into a;
  insert into privado.login_intentos as t (clave, n) values ('i:' || left(p_ip, 80), 1) on conflict (clave) do update
    set n = case when t.desde < now() - interval '15 minutes' then 1 else t.n + 1 end, desde = case when t.desde < now() - interval '15 minutes' then now() else t.desde end returning n into b;
  return a <= 15 and b <= 60;
end $$;
revoke all on function public.login_permitido(text, text, text) from public, authenticated;
grant execute on function public.login_permitido(text, text, text) to anon;

-- 8. PERMISOS: lo mínimo que usa la app
revoke all on public.profiles, public.jobs, public.api_uso, public.resenas_hechas from anon, authenticated;
grant select on public.profiles to authenticated;
grant select, insert, delete on public.jobs to authenticated;
revoke all on function public.handle_new_user() from public, anon, authenticated;
revoke all on function public.delete_my_account(), public.my_rubro() from public, anon;
grant execute on function public.delete_my_account(), public.my_rubro() to authenticated;
revoke all on function privado.cuidar_plan(), privado.cuidar_pedido() from public, anon, authenticated;
