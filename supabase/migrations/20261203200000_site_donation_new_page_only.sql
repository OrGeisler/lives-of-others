-- 3.12 (Or): from December on, a general donation counts as "from the site" only on the site-only Grow page
-- "תרומה דרך האתר" (no click guessing). November stays as it was (click matching).
-- 1) December payments on the old general page (now the nonprofit's "truma" page) are general donations.
update public.payments set kind = 'donation', site_click = null
  where kind = 'site_donation' and coalesce(raw->>'paymentDesc', '') not like 'תרומה דרך האתר%'
    and coalesce(paid_at, created_at) >= '2026-11-30T22:00:00Z';
-- 2) Or's two test payments on the new page (₪1 + ₪2, 3.12) are tests, not donations.
update public.payments set source_link = 'TEST' where asmachta in ('539216070', '539221042');
-- 3) From now on: site_donation = the new page only; memorial/items keep click matching.
create or replace function public.payments_site_click() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.kind = 'site_donation' then
    new.site_click := coalesce(new.raw->>'paymentDesc', '') like 'תרומה דרך האתר%';
  elsif new.kind in ('memorial', 'items') then
    new.site_click := exists (select 1 from site_events e where e.kind = 'pay'
      and e.created_at between coalesce(new.created_at, now()) - interval '15 minutes' and coalesce(new.created_at, now()));
  else
    new.site_click := null;
  end if;
  return new;
end $$;
