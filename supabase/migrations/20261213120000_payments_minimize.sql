-- Keep as little personal data as possible (Or, 13.12.2026).
-- 1) payments.raw keeps only the Grow fields the code reads (page title, sums, dates, references).
--    Card digits, ID numbers, IP addresses and name/phone/email copies are never stored.
-- 2) Payments that did not come through the site keep no payer details (amount, date and page only).
--    Grow keeps the full record and the receipts.

-- Safety copy of the tables this change and the retention migration touch. Not exposed to the API (no grants,
-- schema not in PostgREST), dropped automatically from 27.12.2026 by a daily job that removes itself once done.
create schema if not exists retired_20261213;
revoke all on schema retired_20261213 from public, anon, authenticated;
create table retired_20261213.payments as table public.payments;
create table retired_20261213.donors as table public.donors;
create table retired_20261213.sponsorships as table public.sponsorships;
create table retired_20261213.gifts as table public.gifts;
create table retired_20261213.contact_messages as table public.contact_messages;
create table retired_20261213.updates_log as table public.updates_log;
revoke all on all tables in schema retired_20261213 from public, anon, authenticated, service_role;

create extension if not exists pg_cron with schema pg_catalog;
create or replace function public.drop_retired_20261213() returns void
language plpgsql set search_path = public as $$
begin
  if now() >= '2026-12-27' then
    drop schema if exists retired_20261213 cascade;
    perform cron.unschedule('drop-retired-20261213');
  end if;
end $$;
revoke execute on function public.drop_retired_20261213() from public, anon, authenticated, service_role;
select cron.schedule('drop-retired-20261213', '41 4 * * *', $$select public.drop_retired_20261213()$$);

-- The only Grow keys we keep. Need a new one? Add it here (and say why).
create or replace function public.payment_raw_keep() returns text[]
language sql immutable as $$
  select array[
    'paymentDesc', 'purchasePageTitle', 'purchasePageKey', 'description', 'productData.0.name', -- which page
    'paymentSum', 'amount', 'firstPaymentSum', 'periodicalPaymentSum', 'paymentsNum', 'allPaymentNum', -- sums
    'paymentDate', 'paymentType', 'paymentSource', 'transactionType', 'status', 'statusCode',
    'transactionCode', 'transactionId', 'asmachta', 'directDebitId' -- references (match a row to Grow)
  ]
$$;
revoke execute on function public.payment_raw_keep() from public, anon;
grant execute on function public.payment_raw_keep() to authenticated, service_role;

-- A payment "came through the site" when it is one of the site's own pages, or a donation page linked from the site.
-- Payer details are dropped only when the row is first saved, so re-classifying a row in the admin never erases them.
create or replace function public.payments_minimize() returns trigger
language plpgsql set search_path = public as $$
begin
  if new.raw is not null then
    new.raw := coalesce((select jsonb_object_agg(k, v) from jsonb_each(new.raw) e(k, v) where k = any(public.payment_raw_keep())), '{}'::jsonb);
  end if;
  if tg_op = 'INSERT' and not (new.kind in ('virtual', 'gift', 'birthday') or coalesce(new.site_click, false)) then
    new.payer_name := null; new.payer_phone := null; new.payer_email := null; new.receipt_url := null;
  end if;
  return new;
end $$;

-- Named "zz" so it runs AFTER payments_site_click (same-timing triggers fire in name order) and sees site_click.
create trigger payments_zz_minimize before insert or update on public.payments
  for each row execute function public.payments_minimize();

-- Existing rows (payments_site_click fires only on UPDATE OF kind, so site_click is unchanged).
update public.payments set raw = raw;
update public.payments set payer_name = null, payer_phone = null, payer_email = null, receipt_url = null
 where not (kind in ('virtual', 'gift', 'birthday') or coalesce(site_click, false));
