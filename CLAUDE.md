# lives-of-others — site + admin for עמותת חיים של אחרים

Live: https://lives-of-others.com · Admin: /admin · Two developers (Or, Lev), each with Claude Code.
**New here? Read `docs/ONBOARDING.md`** (setup, how each kind of change deploys, secrets map, accounts).

## Keep this file and the log current (both of you, and your Claude)
- After every task: add ONE line to `docs/WORKLOG.md` (newest first: date · who · what).
- Learned something that changes HOW to work here (a gotcha, a rule, a decision)? Add it to
  "Rules & gotchas" below. Keep this file under ~120 lines: replace stale lines, don't append history.
- Open work lives in GitHub Issues, not in files. Commit these doc updates with the change.

## Stack
- Vite + React 19 + TS + react-router 7. Styles: `src/styles/style.css` (original design) + per-area CSS.
  Hebrew, RTL. No Tailwind.
- Supabase (project `faycqdiwkafubfmnoazw`, eu-central-1): Postgres + RLS, Auth, Storage bucket `media`,
  edge functions `checkout`, `grow-webhook` (`supabase/functions`).
- Vercel: SPA + serverless `api/` (certificate PDF via puppeteer-core + @sparticuz/chromium; email via Resend).
  Everything that needs Chromium is ONE function, `api/cert.ts` (handlers in `api/_lib/h-*.ts`; old URLs kept by
  vercel.json rewrites). Never add another Chromium function: each deploy stores ~70MB per one (free 10GB quota).
- Payments: Grow payment links (no API yet). Receipts: Grow/Morning.

## Layout
- `src/pages` public pages · `src/pages/site` split pages (/dogs /about /homes /volunteer /donate /contact)
- `src/components/home` home sections · `src/admin` staff admin (/admin)
- `src/lib` data hooks, `links.ts` (fixed URLs), `constants.ts` (tiers 25/50/100, gift 180, sources)
- `supabase/migrations` schema (never edit an applied migration; add a new one)
- `scripts/test-rls.mjs` permission tests (runs in a rolled-back transaction)

## Commands
- `npm run dev` (needs `.env.local`, copy `.env.example`) · `npm run build` must pass before commit
- Migrations: `supabase db push` · Functions: `supabase functions deploy <name> --no-verify-jwt --use-api`
- RLS tests: `node scripts/test-rls.mjs` (needs `SUPABASE_DB_PASSWORD` in env)
- Site check (iPhone Safari engine + Android + desktop, every page in both languages + flows: menus, language switch,
  dog → back, 4 checkouts stubbed before Grow, contact forms): copy `scripts/site-check.mjs` next to an installed
  `playwright` (outside the repo) and run `node site-check.mjs [base-url]`. Run it after UI changes and after every deploy. RTL gotcha: never hide things with `left:-9999px` (sideways scroll on iPhone).

## Branches & deploy
- `main` = this app (production). `static-site` = the OLD static site, archive only: never merge the two.
- Vercel is connected to this repo: **every push to `main` deploys production**. Never push to `main`
  directly. Work on a branch → PR (Vercel posts a preview URL on it) → merge once `npm run build` passes.
  Each developer's Claude (Or's and Lev's) merges its own PRs: no approval needed.
- After merging, check Vercel has a deployment for that commit (API `v6/deployments`). On 21.10 a merge didn't
  deploy; trigger one with `POST v13/deployments` + `gitSource {type: github, repoId, ref: main}`.
- Same for DB migrations (`supabase db push`) and edge-function deploys: once the change was agreed in
  chat, ship it (they hit production immediately, so run `npm run build` / `scripts/test-rls.mjs` first).

## Payments flow (how money is matched)
1. Our form (`/checkout`, `checkout` fn) saves donor + sponsorship/gift as `pending`, then redirects to Grow.
2. Grow webhook → `grow-webhook` (auth: `?key=` secret). Real payload has NO statusCode/pageCode:
   use `paymentSum`, `payerPhone`, `paymentDesc` (= Grow page TITLE), `transactionCode`, `invoiceName`.
3. Match by normalized phone (`donors.phone_norm`) + sum → `active`/`paid`. Unmatched → admin "צריך שיוך".
4. Page identified by title: "המלאך השומר…"=virtual, "אימוץ במתנה"=gift, "יום הולדת"=birthday,
   "בדיקות מערכת"=test (1/2/3 ₪). Renaming a Grow page title breaks this: update `ITEM_KIND`.
5. Test mode: add `?test=1` to any site URL → forms go to the Grow test page.
- Grow custom fields (e.g. dog name) are NOT in the webhook payload.
- Only the site's own pages (virtual/gift/birthday/test) are matched or flagged "צריך שיוך"; any other Grow page
  is never flagged. Site-linked donation pages get kinds by title (`DONATION_PAGES`: site_donation / memorial / items);
  any other page is `donation`. paymentDesc = the Grow page "title".
- Grow pages (3.12): Grow closes old-system pages 31.12.2026 (old links = no `NzMwNzY~` prefix). The site's pages were
  duplicated in Grow → Payment Links (row ⋯ → שכפול; a duplicate comes out new-format, same as "עמוד קבוע חדש") with the
  SAME internal names (= paymentDesc), so matching is unchanged. Donate buttons → site-only page "תרומה דרך האתר" (always
  site_click true). Memorial buttons → new pages named "<memorial> - דרך האתר". Since 3.12 site_click = page name
  contains "דרך האתר" (no click matching; November keeps its click-matched values). The old general page (renamed in Grow
  "עמוד תרומה כללי - לינק truma") + the truma short link belong to the nonprofit (kind 'donation'). Grow dog-name dropdowns
  removed from the new virtual + gift pages (3.12): the dog comes from our checkout form, Grow never sends custom fields.
- Working in the Grow admin (grow.website, session is per tab; Or logs in): page data (paymentLinkId, title, link) is in
  each table row's React props (`__reactFiber…` → `memoizedProps.row`). Row ⋯ menus open by coordinates; before any save,
  check the form header (עריכת/שכפול) and the אסמכתא id, because a misplaced click opened the wrong page twice (3.12).
  Grow has no delete for pages, only "לינק פעיל: לא". Test a page with a ₪1 payment before switching site links.
- Those donation-page links are also shared off the site (30.11: ~40% of "site" donations had no site click). A trigger sets
  `payments.site_click` = a `site_events` 'pay' click in the 15 min before. "מדפי האתר", site_stats and `site_money()` (per-period
  totals on the Payments page) count adoption/gift/birthday + donation pages with `site_click` true; null (before 12.11) = unknown, shown apart.

## Rules & gotchas
- Admin guide (`src/admin/pages/Guide.tsx`, admin → מדריך) is the staff's manual: any change to how the admin works,
  what's sent to people, or what staff must do → update the guide in the same PR (Or, 17.10).
- Secrets never in git or chat. Each dev gets their own Supabase/Resend access; `VITE_*` keys are public.
- "Automatically expose new tables" is OFF: every new table needs explicit GRANTs (incl. service_role) + RLS.
  After a migration that adds a table, PostgREST may need `notify pgrst, 'reload schema'`.
- `style.css` loads after page CSS: overrides often need a more specific selector.
- Dog photos: crop keeps the face (`dogs.image_focus`, set in admin "איפה הפנים"); default 50% 18%.
- Admin login is a TEMPORARY shared password (see Issues): replace with per-person logins before real donor data.
- Emails are automatic (texts in `api/_lib/notify.ts`): grow-webhook → `/api/send-certificate` (= `api/cert.ts?op=send`) with `auto` after a paid,
  non-test payment. Gift RECIPIENTS get no automatic email (Or, 9.11): admin → מתנות has two recipient buttons, 💬 WhatsApp (opening it marks the gift sent) and 📧 email (asks first); staff send both together. The old cron is unscheduled. WhatsApp stays manual.
- One field per channel: WhatsApp opened → `gifts.sent_at`; recipient email → `recipient_certificate_sent_at` (only the email
  sets it). On 9.11 the old WhatsApp button set the email field, so admin showed "email sent" when none was (AAR 9.11).
- Dashboard cards: each number links to a list filtered to exactly those rows (a gift-buyer count linked to adopters = empty list).
- Vercel Hobby keeps ~1 hour of runtime logs: check a failed automatic job right away (`vercel logs --scope lives-of-others
  -p lives-of-others-app --since 1h -q <path>`), later the evidence is gone.
- Press/TV items: host the exact clip on our site, never "starts at minute X". Channel 14 archive = DASH manifest with
  `startTime/stopTime` (ms) in the player's requests; `python3 -m yt_dlp --referer https://tv.c14.co.il/` on it, check frames.
- Contact form (both languages) posts to `api/contact.ts`: saves to פניות + emails `CONTACT_NOTIFY_TO` (Vercel env;
  production = Beri, Adi, Tali; preview = Or for tests). Falls back to a direct insert if the API fails. The wa.me it opens is only sent if the visitor taps Send.
- Automatic emails depend on INTERNAL_SECRET being identical in Vercel (production) and Supabase secrets. On 9.11 they differed, so
  every post-payment email got 403 (found on the first real payment). Rotated together; Vercel stores it as a Secret (not pullable).
  Test payments skip the emails, so only a real payment proves this path.
- WhatsApp from admin: `src/admin/WaShare.tsx` (wa.me = text only; files go via the phone's share sheet).
  Marking "sent" there sets the same `*_certificate_sent_at` fields as the email button.
- supabase-js queries are lazy: a fire-and-forget `void supabase.from(...).insert()` never runs. Always `await` or `.then()`.
- Never use emoji in the certificate (server Chromium has no emoji font): use SVG.
- Marketing consent at checkout stays unticked by default (spam law needs explicit opt-in), even if asked to pre-tick it.
- Facts/numbers on the site come from the nonprofit or the DB; don't invent copy figures.
- English site = the SAME pages under `/en` (26.10; App.tsx mounts the route tree twice). Every visible text goes through
  `useLang()` (`src/lib/lang.ts`): `t(he, en)`, internal links `to(path)`, DB text `db(he, en)` (dogs/team/fallen `*_en`).
  New text or page → write both languages in the same PR. Never add an English-only page or a Hebrew-only string.
  Check: no Hebrew on any /en page and same structure as Hebrew (`scripts/en-hebrew-leak.mjs`, `scripts/en-structure-diff.mjs`).
  Payments use the same Grow pages; EN contact inquiries are tagged [EN].
- SEO: each public route gets a static head + text from `scripts/prerender-meta.mjs` (postbuild, also writes
  sitemap.xml). New public route → add it there. Every page carries hreflang he/en/x-default (also in the sitemap); /dogs and
  /virtual-adoption link every dog in the static HTML. Lighthouse (`npx lighthouse@12`, mobile) after big visual changes. The SPA fallback is `spa.html`, not `index.html`.
  Nonprofit facts for search/AI live in that script (ORG, FAQ, EN_HTML) and `public/llms.txt`: change both together.
- Photos: after adding a JPG to public/assets/img run `python3 scripts/optimize-images.py` (compresses, writes a 700px
  `-sm.jpg` and `src/lib/imgVariants.ts`); render card photos with `<img {...sized(src)}>` (src/lib/img.ts) so phones get the small copy.
  Background videos never autoPlay: `useDeferredPlay` (src/lib/deferVideo.ts) starts them after load; encode at display size
  (13.11: hero autoplay + 1400px photos made phone LCP 17s; after the fix ~5s on the local build).
- Thank-you videos from the nonprofit (Drive) arrive as 4K/HEVC, 20-260MB: admin refuses >50MB and HEVC doesn't play
  everywhere. Re-encode to 540px-wide H.264 + AAC, faststart (3-8MB), then set `dogs.thanks_video_url`. Match each to its dog
  by comparing frames with the site photo. A new or re-activated dog needs a production redeploy for its static page + sitemap.
- Pages are lazy chunks renamed on every deploy: always load pages via `lazyPage` (src/lib/staleChunks.tsx), never bare `lazy`, or open tabs go white after a deploy.
- Old phones: `vite.config.ts` uses `@vitejs/plugin-legacy` (Safari 13 / Chrome 80 + polyfills). Without it Vite 8
  targets 2023+ browsers and older iPhones get a white screen. Check after build: `npx es-check@8 es2020 'dist/assets/*.js' --module`.
- Accessibility: own menu `src/components/A11yMenu.tsx` (no third-party widget) + statement `/accessibility` and
  `/en/accessibility` (`src/pages/Accessibility.tsx`; update its date/limitations when the site changes). Brand colours fixed
  6.12 (Or): WhatsApp green keeps its colour with dark text (`--wa-ink`), white-text turquoise uses `--gold-btn` (#1B7D87),
  pink is #D42C63. axe color-contrast: 0 failures on 12 pages. New coloured button → check contrast (4.5:1) before shipping.
  No cookie banner: the site sets no tracking cookies (only embeds do); keep it that way or add consent first.
- Personal data minimization (Or, 13.12): trigger `payments_zz_minimize` keeps only `payment_raw_keep()` keys in
  `payments.raw` (no card digits, ID numbers, IPs, name copies) and nulls payer name/phone/email on non-site payments.
  Need a new Grow field? Add it to the keep list. `purge_personal_data()` runs daily (pg_cron): checkout forms never paid/started + orphan
  checkout donors after 60 days (hand-entered rows and canceled gifts are never purged), handled contact messages after 1 year. New table with personal data → add it to the purge.
- Privacy law (Amendment 13, in force 14.8.2025; checked against primary sources 6.12): no Israeli rule requires a cookie
  banner (the site sets no cookies; YouTube via youtube-nocookie). Every form that asks for personal data must show the s.11
  notice: voluntary + what happens without it, purpose, controller + contact, who receives it, right to see/correct
  (Contact.tsx, Checkout.tsx; full text in Privacy.tsx). A new form → add the same notice. No registration / privacy officer
  needed (small amuta); security regs "basic" level duties are the nonprofit's paperwork, not code.
- Visit stats (12.11): our own, not a third-party tool. `src/lib/track.ts` posts page views + WhatsApp/payment clicks to
  `site_events` (anon insert only; no cookies/IP; random id in sessionStorage); admin → סטטיסטיקה reads `site_stats(days)`.
  Counts only on lives-of-others.com, never admin, bots/Playwright (`navigator.webdriver`) or a browser with a staff login.
  Vercel Web Analytics was skipped: Hobby has no API, so staff couldn't see it in admin. Privacy page describes it: keep in sync.
- Google Search Console (Or's Google account, property `https://lives-of-others.com/`) is verified by
  `public/google90aab82532d797ee.html`. Never delete it.
