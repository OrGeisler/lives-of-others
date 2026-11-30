-- 30.11 (Or): "תרומה מהאתר" was decided by the Grow page title only, but the nonprofit also shares those links
-- elsewhere (Facebook, WhatsApp). A donation-page payment now counts as "from the site" only when someone clicked a
-- payment button on our site (site_events kind 'pay') in the 15 minutes before it arrived.
-- Not exact: a visitor whose browser blocks our counter shows as "elsewhere"; a click by one visitor can match
-- another person's payment. Adoption/gift/birthday payments go through our own form, so they are always the site's.
alter table public.payments add column site_click boolean;
comment on column public.payments.site_click is 'Donation-page payments only (site_donation/memorial/items): a site payment-button click came in the 15 min before. Null for other kinds.';

create or replace function public.payments_site_click() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.kind in ('site_donation', 'memorial', 'items') then
    new.site_click := exists (select 1 from site_events e where e.kind = 'pay'
      and e.created_at between coalesce(new.created_at, now()) - interval '15 minutes' and coalesce(new.created_at, now()));
  else
    new.site_click := null;
  end if;
  return new;
end $$;
create trigger payments_site_click before insert or update of kind on public.payments
  for each row execute function public.payments_site_click();

-- Backfill (site_events started 12.11; older donation-page payments can't be told apart and stay null = unknown)
update public.payments p set site_click = exists (select 1 from site_events e where e.kind = 'pay'
    and e.created_at between p.created_at - interval '15 minutes' and p.created_at)
  where p.kind in ('site_donation', 'memorial', 'items') and p.created_at >= '2026-11-12T12:00:00Z';

-- One JSON with everything the admin page shows, for the last p_days days (Israel dates).
create or replace function public.site_stats(p_days int default 30) returns json
language plpgsql stable security definer set search_path = public as $$
declare
  since timestamptz := date_trunc('day', now() at time zone 'Asia/Jerusalem') at time zone 'Asia/Jerusalem' - make_interval(days => greatest(p_days, 1) - 1);
  prev timestamptz := since - make_interval(days => greatest(p_days, 1));
  today timestamptz := date_trunc('day', now() at time zone 'Asia/Jerusalem') at time zone 'Asia/Jerusalem';
  r json;
begin
  if not public.is_staff() then raise exception 'staff only'; end if;
  with e as (select * from site_events where created_at >= since),
  v as (select visit, min(source) source, min(device) device, min(lang) lang, count(*) filter (where kind = 'view') views
        from e group by visit),
  -- '/en/dogs/rex' and '/dogs/rex' are the same page
  p as (select regexp_replace(path, '^/en(?=/|$)', '') as page, kind from e),
  pg as (select case when page = '' then '/' else page end page, kind from p)
  select json_build_object(
    'days', p_days,
    'visits', (select count(*) from v),
    'views', (select coalesce(sum(views), 0) from v),
    'wa', (select count(*) from e where kind = 'wa'),
    'pay', (select count(*) from e where kind = 'pay'),
    'today', (select count(distinct visit) from site_events where created_at >= today),
    'prev_visits', (select count(distinct visit) from site_events where created_at >= prev and created_at < since),
    'one_page', (select count(*) from v where views <= 1),
    'inquiries', (select count(*) from contact_messages where created_at >= since and coalesce(topic, '') not like '%בדיק%'),
    'site_payments', (select count(*) from payments where coalesce(paid_at, created_at) >= since
                      and (kind in ('virtual', 'gift', 'birthday') or site_click is not false)
                      and kind in ('virtual', 'gift', 'birthday', 'site_donation', 'memorial', 'items')),
    'site_sum', (select coalesce(sum(sum), 0) from payments where coalesce(paid_at, created_at) >= since
                 and (kind in ('virtual', 'gift', 'birthday') or site_click is not false)
                      and kind in ('virtual', 'gift', 'birthday', 'site_donation', 'memorial', 'items')),
    'daily', (select coalesce(json_agg(d order by d.day), '[]') from (
        select (created_at at time zone 'Asia/Jerusalem')::date as day, count(distinct visit) visits, count(*) filter (where kind = 'view') views
        from e group by 1) d),
    'hours', (select coalesce(json_agg(h order by h.hour), '[]') from (
        select extract(hour from created_at at time zone 'Asia/Jerusalem')::int as hour, count(distinct visit) visits
        from e group by 1) h),
    'weekdays', (select coalesce(json_agg(w order by w.dow), '[]') from (
        select extract(dow from created_at at time zone 'Asia/Jerusalem')::int as dow, count(distinct visit) visits
        from e group by 1) w),
    'pages', (select coalesce(json_agg(x), '[]') from (
        select page, count(*) views from pg where kind = 'view' group by 1 order by 2 desc limit 12) x),
    'dogs', (select coalesce(json_agg(x), '[]') from (
        select d.name, d.slug, count(*) views
        from pg join dogs d on d.slug = substring(pg.page from '^/(?:dogs|virtual-adoption)/([^/?#]+)')
        where pg.kind = 'view' group by d.name, d.slug order by 3 desc limit 10) x),
    'wa_pages', (select coalesce(json_agg(x), '[]') from (
        select page, count(*) clicks from pg where kind = 'wa' group by 1 order by 2 desc limit 8) x),
    'sources', (select coalesce(json_agg(x), '[]') from (
        select coalesce(source, 'direct') source, count(*) visits from v group by 1 order by 2 desc limit 12) x),
    'devices', (select coalesce(json_agg(x), '[]') from (
        select coalesce(device, 'desktop') device, count(*) visits from v group by 1 order by 2 desc) x),
    'langs', (select coalesce(json_agg(x), '[]') from (
        select coalesce(lang, 'he') lang, count(*) visits from v group by 1 order by 2 desc) x)
  ) into r;
  return r;
end $$;
revoke all on function public.site_stats(int) from public, anon;
grant execute on function public.site_stats(int) to authenticated;

-- Admin → תשלומים: how much came in from the site per period (Or, 30.11). Israel dates. Test payments excluded.
-- "site" = adoption/gift/birthday (our own form) + donation-page payments with a site click before them
--   (site_click null = before 12.11, when clicks weren't counted yet: counted as the site's, as before this change).
-- "other" = the same donation pages, no site click before them (the link was shared elsewhere).
create or replace function public.site_money() returns json
language plpgsql stable security definer set search_path = public as $$
declare
  today timestamptz := date_trunc('day', now() at time zone 'Asia/Jerusalem') at time zone 'Asia/Jerusalem';
  month timestamptz := date_trunc('month', now() at time zone 'Asia/Jerusalem') at time zone 'Asia/Jerusalem';
  r json;
begin
  if not public.is_staff() then raise exception 'staff only'; end if;
  with p as (
    select coalesce(paid_at, created_at) t, coalesce(sum, 0) s,
           (kind in ('virtual', 'gift', 'birthday') or site_click is not false) as site
    from payments
    where kind in ('virtual', 'gift', 'birthday', 'site_donation', 'memorial', 'items')
      and coalesce(source_link, '') <> 'TEST' and coalesce(paid_at, created_at) >= least(month - interval '1 month', today - interval '29 days')
  ),
  periods(key, since, until) as (values
    ('month', month, now()),
    ('prev_month', month - interval '1 month', month),
    ('d7', today - interval '6 days', now()),
    ('d30', today - interval '29 days', now()))
  select json_object_agg(key, json_build_object(
      'site_sum', (select coalesce(sum(s), 0) from p where site and t >= since and t < until),
      'site_n', (select count(*) from p where site and t >= since and t < until),
      'other_sum', (select coalesce(sum(s), 0) from p where not site and t >= since and t < until),
      'other_n', (select count(*) from p where not site and t >= since and t < until)))
  from periods into r;
  return r;
end $$;
revoke all on function public.site_money() from public, anon;
grant execute on function public.site_money() to authenticated;
