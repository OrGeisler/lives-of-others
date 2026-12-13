-- Retention (Or, 13.12.2026): personal data is deleted when it is no longer needed. Daily (pg_cron):
--   * checkout forms that were never paid or activated (pending adoptions/gifts, or adoptions canceled before
--     they started), 60 days after the form (or its cancellation). Rows staff entered by hand are never purged
--     (checkout rows are the ones with donors.consent_terms_at), and canceled gifts stay (admin can restore them).
--   * a form whose phone has a payment waiting in "צריך שיוך" is kept until that payment is linked.
--   * donor rows from checkout left with no adoption, gift or payment, after 60 days.
--   * handled contact messages, one year after they were handled.

-- One-time: remove the test records (issue #6). Test identity = a phone that paid only on the Grow test page.
do $$
declare ids uuid[];
begin
  select array_agg(d.id) into ids from public.donors d
   where d.phone_norm in (select distinct public.norm_phone(payer_phone) from public.payments where source_link = 'TEST' and payer_phone is not null)
     and not exists (select 1 from public.payments p where public.norm_phone(p.payer_phone) = d.phone_norm and coalesce(p.source_link, '') <> 'TEST');
  delete from public.payments where source_link = 'TEST';
  if ids is not null then
    delete from public.gifts where buyer_donor_id = any(ids);
    delete from public.donors where id = any(ids); -- sponsorships + updates_log cascade
  end if;
end $$;

create or replace function public.purge_personal_data() returns json
language plpgsql security definer set search_path = public as $$
declare
  cut timestamptz := now() - interval '60 days';
  n_sp int; n_g int; n_d int; n_c int;
begin
  create temp table _waiting on commit drop as
    select distinct public.norm_phone(payer_phone) p from payments where needs_review and payer_phone is not null;

  delete from sponsorships s using donors d
   where d.id = s.donor_id and d.consent_terms_at is not null
     and s.started_at is null and s.last_payment_at is null
     and s.status in ('pending', 'canceled') and greatest(s.created_at, s.canceled_at) < cut
     and not exists (select 1 from payments p where p.sponsorship_id = s.id)
     and coalesce(d.phone_norm, '') not in (select p from _waiting where p is not null);
  get diagnostics n_sp = row_count;

  delete from gifts g using donors d
   where d.id = g.buyer_donor_id and d.consent_terms_at is not null
     and g.status = 'pending' and g.sent_at is null and g.created_at < cut
     and not exists (select 1 from payments p where p.gift_id = g.id)
     and coalesce(d.phone_norm, '') not in (select p from _waiting where p is not null);
  get diagnostics n_g = row_count;

  delete from donors d
   where d.consent_terms_at is not null and d.created_at < cut
     and not exists (select 1 from sponsorships s where s.donor_id = d.id)
     and not exists (select 1 from gifts g where g.buyer_donor_id = d.id)
     and not exists (select 1 from payments p where p.donor_id = d.id)
     and coalesce(d.phone_norm, '') not in (select p from _waiting where p is not null);
  get diagnostics n_d = row_count;

  delete from contact_messages where handled_at < now() - interval '1 year';
  get diagnostics n_c = row_count;

  drop table _waiting;
  return json_build_object('sponsorships', n_sp, 'gifts', n_g, 'donors', n_d, 'contact_messages', n_c);
end $$;
revoke execute on function public.purge_personal_data() from public, anon, authenticated;

select cron.schedule('purge-personal-data', '23 3 * * *', $$select public.purge_personal_data()$$);
select public.purge_personal_data();
