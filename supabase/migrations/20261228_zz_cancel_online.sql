-- Un admin puede cancelar una donación online (Mercado Pago / PayPal) que quedó pendiente, y deshacerlo.
-- No permite aprobarla a mano ni tocar una ya aprobada: eso depende del pago real.
create or replace function public.admin_cancel_online(p_id uuid, p_cancel boolean)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not coalesce(is_admin(), false) then raise exception 'Sin permiso' using errcode = '42501'; end if;
  update donations set status = case when p_cancel then 'cancelled' else 'pending' end
  where id = p_id and provider in ('mercadopago','paypal')
    and status = case when p_cancel then 'pending' else 'cancelled' end;
  if not found then raise exception 'La donación ya cambió de estado. Actualizá la página.'; end if;
end $$;
revoke all on function public.admin_cancel_online(uuid, boolean) from public, anon;
grant execute on function public.admin_cancel_online(uuid, boolean) to authenticated;
