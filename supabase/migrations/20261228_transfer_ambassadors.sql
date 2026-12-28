-- Transferencia bancaria con comprobante + embajadores + configuración desde admin.html.

-- Embajadores: cada uno tiene su link (?ref=slug) y su meta.
create table public.ambassadors (
  slug text primary key check (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$' and length(slug) <= 80),
  name text not null check (length(trim(name)) between 1 and 120),
  goal_usd numeric not null default 500 check (goal_usd > 0),   -- meta sin duplicar
  message text check (length(message) <= 300),
  active boolean not null default true,
  created_at timestamptz not null default now()
);
alter table public.ambassadors enable row level security;
create policy "admins gestionan embajadores" on public.ambassadors
  for all to authenticated using (public.is_admin()) with check (public.is_admin());
grant select, insert, update on public.ambassadors to authenticated;

-- Donaciones: transferencia, moneda, comprobante y embajador.
alter table public.donations drop constraint donations_provider_check;
alter table public.donations add constraint donations_provider_check
  check (provider in ('mercadopago','paypal','transfer','offline'));
alter table public.donations
  add column transfer_currency text check (transfer_currency in ('ARS','USD')),
  add column receipt_path text,
  add column ambassador text references public.ambassadors(slug) on update cascade;
create index donations_ambassador_idx on public.donations (ambassador);

-- Datos bancarios y contacto, editables desde el panel.
alter table public.campaign_settings
  add column bank_accounts jsonb not null default '{}'::jsonb,  -- {"ARS":{"holder","bank","alias","cbu"},"USD":{...}}
  add column contact text;
create policy "admins editan configuracion" on public.campaign_settings
  for update to authenticated using (public.is_admin()) with check (public.is_admin());
revoke update on public.campaign_settings from anon, authenticated;
grant update (ars_per_usd, ends_at, bank_accounts, contact, updated_at) on public.campaign_settings to authenticated;

-- Comprobantes: bucket privado. Los sube la edge function transfer-receipt; solo los ven los admins.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('receipts', 'receipts', false, 5242880, array['image/jpeg','image/png','image/webp','application/pdf']);
create policy "admins ven comprobantes" on storage.objects
  for select to authenticated using (bucket_id = 'receipts' and public.is_admin());

-- El admin confirma o rechaza una transferencia (puede corregir el monto realmente recibido).
create or replace function public.admin_review_transfer(p_id uuid, p_status text, p_amount_usd numeric default null)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not coalesce(is_admin(), false) then raise exception 'Sin permiso' using errcode = '42501'; end if;
  if p_status not in ('approved','pending','cancelled') then raise exception 'Estado inválido'; end if;
  if p_amount_usd is not null and not (p_amount_usd > 0 and p_amount_usd <= 1000000) then raise exception 'Monto inválido'; end if;
  update donations set
    status = p_status,
    amount_usd = coalesce(p_amount_usd, amount_usd),
    approved_at = case when p_status = 'approved' then coalesce(approved_at, now()) end,
    payments_received = case when p_status = 'approved' then 1 else 0 end
  where id = p_id and provider = 'transfer';
  if not found then raise exception 'No se encontró la transferencia'; end if;
end $$;
revoke all on function public.admin_review_transfer(uuid, text, numeric) from public, anon;
grant execute on function public.admin_review_transfer(uuid, text, numeric) to authenticated;

-- Lecturas públicas
create or replace function public.get_campaign() returns json language sql stable security definer set search_path = public as $$
  select json_build_object(
    'goal_usd', s.goal_usd, 'match_multiplier', s.match_multiplier, 'ars_per_usd', s.ars_per_usd, 'ends_at', s.ends_at,
    'contact', s.contact,
    'given_usd', coalesce(sum(d.total_usd), 0),
    'raised_usd', coalesce(sum(d.total_usd), 0) * s.match_multiplier,
    'donors', count(d.id),
    'by_area', coalesce((select json_object_agg(area, t) from (
        select coalesce(area,'general') as area, sum(total_usd) * s.match_multiplier as t
        from donations where status = 'approved' group by 1) x), '{}'::json))
  from campaign_settings s left join donations d on d.status = 'approved' group by s.id;
$$;

create or replace function public.get_ambassadors()
returns table (slug text, name text, message text, goal_usd numeric, raised_usd numeric, donors bigint)
language sql stable security definer set search_path = public as $$
  select a.slug, a.name, a.message, a.goal_usd * s.match_multiplier,
         coalesce(sum(d.total_usd), 0) * s.match_multiplier, count(d.id)
  from ambassadors a cross join campaign_settings s
  left join donations d on d.ambassador = a.slug and d.status = 'approved'
  where a.active and s.id = 1
  group by a.slug, s.match_multiplier
  order by 5 desc, a.name;
$$;
revoke all on function public.get_ambassadors() from public;
grant execute on function public.get_ambassadors() to anon, authenticated;

drop function public.get_donors(int, int);
create function public.get_donors(p_limit int default 60, p_offset int default 0)
returns table (id uuid, display_name text, amount_usd numeric, months int, total_usd numeric,
  matched_usd numeric, message text, dedication text, area text, approved_at timestamptz, ambassador text)
language sql stable security definer set search_path = public as $$
  select d.id, case when d.anonymous then 'Anónimo' else d.name end, d.amount_usd, d.months, d.total_usd,
         d.total_usd * (select match_multiplier from campaign_settings where id = 1),
         d.message, d.dedication, d.area, coalesce(d.approved_at, d.created_at), d.ambassador
  from donations d where d.status = 'approved'
  order by coalesce(d.approved_at, d.created_at) desc
  limit least(greatest(p_limit, 1), 500) offset greatest(p_offset, 0);
$$;
revoke all on function public.get_donors(int,int) from public;
grant execute on function public.get_donors(int,int) to anon, authenticated;
