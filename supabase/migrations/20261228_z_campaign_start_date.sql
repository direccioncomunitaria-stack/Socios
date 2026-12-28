-- Fecha de inicio visible en la página y editable desde el panel.
grant update (starts_at) on public.campaign_settings to authenticated;
create or replace function public.get_campaign() returns json language sql stable security definer set search_path = public as $$
  select json_build_object(
    'goal_usd', s.goal_usd, 'match_multiplier', s.match_multiplier, 'ars_per_usd', s.ars_per_usd, 'starts_at', s.starts_at, 'ends_at', s.ends_at,
    'contact', s.contact,
    'given_usd', coalesce(sum(d.total_usd), 0),
    'raised_usd', coalesce(sum(d.total_usd), 0) * s.match_multiplier,
    'donors', count(d.id),
    'by_area', coalesce((select json_object_agg(area, t) from (
        select coalesce(area,'general') as area, sum(total_usd) * s.match_multiplier as t
        from donations where status = 'approved' group by 1) x), '{}'::json))
  from campaign_settings s left join donations d on d.status = 'approved' group by s.id;
$$;
