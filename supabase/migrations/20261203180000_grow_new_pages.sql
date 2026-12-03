-- 3.12: switch the site to Grow's new-format pages (Grow closes old-system pages on 31.12.2026).
-- New pages are duplicates of the old ones (same titles, so grow-webhook matches them unchanged), made in
-- Grow → Payment Links. The site's donate buttons now use the site-only page "תרומה דרך האתר" (src/lib/links.ts).
update public.site_settings set value = value || jsonb_build_object(
  'grow_virtual', 'https://pay.grow.link/NzMwNzY~ac376da235f2d6deca70a5c886972cb9-NDQwMjcwOA',
  'grow_gift', 'https://pay.grow.link/NzMwNzY~01b095e81b5f75459aa4788a8cc1295a-NDQwMjcwNQ',
  'grow_birthday', 'https://pay.grow.link/NzMwNzY~5d59ea1410f1b724c2d2316235e4128a-NDQwMjcwMA',
  'grow_test', 'https://pay.grow.link/NzMwNzY~1a8d3546fba920c68778e798837dbd74-NDQwMjY5Mg',
  'donate_url', 'https://pay.grow.link/NzMwNzY~20980104632a0d4e630d7d637777673c-NDQwMjY4MA')
where key = 'links';
-- Memorial homes: old page → its duplicate (יאיר כץ, סמ"ר עדי צור, שני גבאי)
update public.fallen set grow_link = 'https://pay.grow.link/NzMwNzY~bd4b23a28e0b533ed05fe40657f08a4b-NDQwMjcxNg'
  where grow_link = 'https://pay.grow.link/NzMwNzY~e559cf60c4fbcd87718be66364ec6495-Mzg0MjI5Nw';
update public.fallen set grow_link = 'https://pay.grow.link/NzMwNzY~476aba8a84cfb3f0dd51cb29a3e85ed2-NDQwMjcxOA'
  where grow_link = 'https://pay.grow.link/NzMwNzY~18956d40360336e249b131564b23c5a1-Mzg0MjI5Mg';
update public.fallen set grow_link = 'https://pay.grow.link/NzMwNzY~73257e6de6081e3703190fa3b5ed5648-NDQwMjcyMQ'
  where grow_link = 'https://pay.grow.link/NzMwNzY~f75305ca1aba6a0174e2817e1fb4d7f6-Mzg0MjI4Ng';
