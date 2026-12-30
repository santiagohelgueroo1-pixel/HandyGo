-- Saca los permisos especiales que tenían las cuentas de demostración. Se ejecuta una sola vez, con la app nueva ya publicada.
create or replace function pg_temp.cambiar(f regprocedure, viejo text, nuevo text) returns void language plpgsql as $$
declare d text := pg_get_functiondef(f);
begin
  if position(viejo in d) = 0 then raise exception 'no encontré el texto en %', f; end if;
  execute replace(d, viejo, nuevo);
end $$;
select pg_temp.cambiar('public.handle_new_user()', $x$new.email like '%.demo@handygo.app'$x$, 'false');
select pg_temp.cambiar('privado.cuidar_plan()', $x$if not exists (select 1 from auth.users u where u.id = new.id and u.email in ('daniel.demo@handygo.app', 'graciela.demo@handygo.app')) and new.data ? 'rev' then$x$, $x$if new.data ? 'rev' then$x$);
select pg_temp.cambiar('public.add_review(uuid, jsonb, text)', $x$ or (j.demo_prov = me::text and p_prov = me))$x$, ')');
select pg_temp.cambiar('privado.cuidar_pedido()', $x$if new.id !~ '^[a-z0-9-]{4,40}$'$x$, $x$if new.demo_prov is not null or new.id !~ '^[a-z0-9-]{4,40}$'$x$);
select pg_temp.cambiar('public.job_patch(text, jsonb, jsonb, jsonb)', $x$or (rol = 'cliente' and j.estado = 'nuevo' and coalesce(o->>'pid', '') !~ '^[0-9a-f]{8}-[0-9a-f]{4}-')$x$, '');
