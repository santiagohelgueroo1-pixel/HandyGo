-- HandyGo · las consultas a Handy se descuentan en el servidor. Se puede ejecutar más de una vez. No borra datos de usuarios.
create table if not exists privado.consultas (
  uid uuid not null references auth.users(id) on delete cascade, conv text not null, n integer not null default 0,
  created_at timestamptz not null default now(), primary key (uid, conv));
alter table privado.consultas enable row level security;
revoke all on privado.consultas from public, anon, authenticated;

-- ¿Esta conversación ya está paga? (dura 7 días). Cuenta los mensajes para que una consulta no sea infinita.
create or replace function public.chat_abierta(p_conv text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_n integer;
begin
  if auth.uid() is null then raise exception 'sin_sesion'; end if;
  update privado.consultas set n = n + 1 where uid = auth.uid() and conv = p_conv and created_at > now() - interval '7 days' returning n into v_n;
  return jsonb_build_object('abierta', v_n is not null, 'n', coalesce(v_n, 0));
end $$;

-- Cobra 1 consulta por conversación (si ya se cobró, no hace nada)
create or replace function public.chat_cobrar(p_conv text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare perfil public.profiles; v_cr integer;
begin
  if auth.uid() is null then raise exception 'sin_sesion'; end if;
  if p_conv is null or p_conv !~ '^[a-z0-9]{4,40}$' then raise exception 'conversacion_invalida'; end if;
  select * into perfil from public.profiles where id = auth.uid() for update;
  v_cr := coalesce((perfil.data->>'cr')::integer, 0);
  if exists (select 1 from privado.consultas where uid = auth.uid() and conv = p_conv and created_at > now() - interval '7 days') then
    return jsonb_build_object('ok', true, 'cobrada', false, 'cr', v_cr);
  end if;
  if perfil.tipo is distinct from 'u' then return jsonb_build_object('ok', false, 'cr', 0); end if;
  if perfil.data->'plus' is distinct from 'true'::jsonb then
    if v_cr <= 0 then return jsonb_build_object('ok', false, 'cr', 0); end if;
    v_cr := v_cr - 1;
    update public.profiles set data = jsonb_set(data, '{cr}', to_jsonb(v_cr)) where id = auth.uid();
  end if;
  delete from privado.consultas where uid = auth.uid() and created_at < now() - interval '7 days';
  insert into privado.consultas (uid, conv) values (auth.uid(), p_conv);
  return jsonb_build_object('ok', true, 'cobrada', true, 'cr', v_cr);
end $$;
revoke all on function public.chat_abierta(text), public.chat_cobrar(text) from public, anon;
grant execute on function public.chat_abierta(text), public.chat_cobrar(text) to authenticated;
