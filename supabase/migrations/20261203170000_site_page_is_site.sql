-- 3.12 (Or): the site's donate buttons now go to their own Grow page "תרומה דרך האתר", linked from nowhere else.
-- A payment on it is the site's by definition, with or without a counted click.
create or replace function public.payments_site_click() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.kind in ('site_donation', 'memorial', 'items') then
    new.site_click := coalesce(new.raw->>'paymentDesc', '') like 'תרומה דרך האתר%'
      or exists (select 1 from site_events e where e.kind = 'pay'
        and e.created_at between coalesce(new.created_at, now()) - interval '15 minutes' and coalesce(new.created_at, now()));
  else
    new.site_click := null;
  end if;
  return new;
end $$;
