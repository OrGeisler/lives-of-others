-- 3.12 (Or): the site's memorial buttons go to their own Grow pages, renamed "<memorial page> - דרך האתר".
-- From now on a memorial (or any donation-page) payment is the site's only when its page name says "דרך האתר";
-- no click matching. The old memorial pages and "תרומה כללית - הוראת קבע" are shared elsewhere → site_click false.
create or replace function public.payments_site_click() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.kind in ('site_donation', 'memorial', 'items') then
    new.site_click := coalesce(new.raw->>'paymentDesc', '') like '%דרך האתר%';
  else
    new.site_click := null;
  end if;
  return new;
end $$;
