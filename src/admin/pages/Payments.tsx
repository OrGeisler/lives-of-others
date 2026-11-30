import { useEffect, useState } from 'react'
import { TIER_AMOUNTS } from '../../lib/constants'
import { supabase } from '../../lib/supabase'
import Modal from '../Modal'
import { Empty, Field, Help, PageHead, fail, toast } from '../ui'
import { useDogsLite } from '../useDogsLite'
import { fmtDate, shekel } from '../util'

type Payment = {
  id: string; kind: string; sum: number | null; status: string | null; asmachta: string | null; receipt_url: string | null
  payer_name: string | null; payer_phone: string | null; payer_email: string | null; needs_review: boolean
  paid_at: string | null; created_at: string; dogs?: { name: string } | null
  source_link?: string | null; site_click?: boolean | null; raw?: { paymentDesc?: string; transactionType?: string } | null
}
// Grow pages the site sends people to (matched by page title in grow-webhook); everything else is a general donation
const SITE_KINDS = ['virtual', 'gift', 'birthday', 'site_donation', 'memorial', 'items']
// Donation pages (general donation, memorial, equipment): their links are also shared outside the site, so a payment
// counts as "from the site" only if a site payment button was clicked in the 15 minutes before it (payments.site_click).
const DONATION_KINDS = ['site_donation', 'memorial', 'items']
type Money = { site_sum: number; site_n: number; other_sum: number; other_n: number; unknown_sum: number; unknown_n: number }
const PERIODS: [string, string][] = [['month', 'החודש'], ['prev_month', 'החודש הקודם'], ['d7', '7 הימים האחרונים'], ['d30', '30 הימים האחרונים']]
const KIND: Record<string, string> = { virtual: 'אימוץ וירטואלי', gift: 'מתנה', birthday: 'יום הולדת', donation: 'תרומה (דף אחר ב-Grow)', site_donation: 'תרומה מהאתר', memorial: 'הנצחה', items: 'תרומה לציוד' }

export default function Payments() {
  const dogs = useDogsLite()
  const [list, setList] = useState<Payment[] | null>(null)
  const [all, setAll] = useState(false) // default: only the site's own Grow pages
  const [money, setMoney] = useState<Record<string, Money> | null>(null)
  const [match, setMatch] = useState<Payment | null>(null)
  const [dogId, setDogId] = useState('')
  const [tier, setTier] = useState(50)

  const refresh = async () => {
    let q = supabase.from('payments').select('*, dogs(name)')
    if (!all) q = q.in('kind', SITE_KINDS).or('kind.in.(virtual,gift,birthday),site_click.is.true')
    const { data } = await q.order('needs_review', { ascending: false }).order('created_at', { ascending: false }).limit(200)
    setList((data ?? []) as Payment[])
  }
  useEffect(() => { supabase.rpc('site_money').then(({ data }) => setMoney(data as Record<string, Money> | null)) }, [])
  useEffect(() => { refresh() }, [all]) // eslint-disable-line react-hooks/exhaustive-deps

  // Candidates a payment can be linked to: adoptions/gifts that filled our form but are still waiting for payment
  type Cand = { id: string; label: string; sub: string; phone: string | null }
  const [cands, setCands] = useState<{ sps: Cand[]; gifts: Cand[] }>({ sps: [], gifts: [] })
  const openMatch = async (p: Payment) => {
    setMatch(p); setDogId(''); setTier(TIER_AMOUNTS.includes(Number(p.sum)) ? Number(p.sum) : 50)
    const [sp, gf] = await Promise.all([
      supabase.from('sponsorships').select('id, tier, status, donors(honor_name, phone), dogs(name)').in('status', ['pending', 'failed']).order('created_at', { ascending: false }),
      supabase.from('gifts').select('id, recipient_name, donors(honor_name, phone), dogs(name)').eq('status', 'pending').order('created_at', { ascending: false }),
    ])
    type SpRow = { id: string; tier: number; status: string; donors: { honor_name: string | null; phone: string | null } | null; dogs: { name: string } | null }
    type GRow = { id: string; recipient_name: string | null; donors: { honor_name: string | null; phone: string | null } | null; dogs: { name: string } | null }
    setCands({
      sps: ((sp.data ?? []) as unknown as SpRow[]).map(x => ({ id: x.id, label: `${x.donors?.honor_name ?? '—'} · ${x.dogs?.name ?? ''}`, sub: `${x.tier} ₪ לחודש${x.status === 'failed' ? ' · חיוב נכשל' : ' · ממתין'}`, phone: x.donors?.phone ?? null })),
      gifts: ((gf.data ?? []) as unknown as GRow[]).map(x => ({ id: x.id, label: `${x.donors?.honor_name ?? '—'} → ${x.recipient_name ?? ''}`, sub: `מתנה · ${x.dogs?.name ?? ''}`, phone: x.donors?.phone ?? null })),
    })
  }
  const done = (msg: string) => { toast(msg); setMatch(null); refresh() }
  const linkSp = async (id: string) => { if (!fail((await supabase.rpc('link_payment_to_sponsorship', { p_payment: match!.id, p_sponsorship: id })).error, 'השיוך')) done('שויך — האימוץ פעיל ✓') }
  const linkGift = async (id: string) => { if (!fail((await supabase.rpc('link_payment_to_gift', { p_payment: match!.id, p_gift: id })).error, 'השיוך')) done('שויך למתנה ✓') }
  const asVirtual = async () => {
    if (!dogId) { toast('בחרו כלב', true); return }
    if (!fail((await supabase.rpc('payment_new_sponsorship', { p_payment: match!.id, p_dog: dogId, p_tier: tier })).error, 'השיוך')) done('נוסף מאמץ וירטואלי חדש ✓')
  }
  const asKind = async (p: Payment, kind: string) => {
    if (!confirm('לסמן את התשלום כתרומה רגילה (לא אימוץ ולא מתנה)?')) return
    if (!fail((await supabase.from('payments').update({ kind, needs_review: false }).eq('id', p.id)).error, 'השיוך')) { toast('עודכן ✓'); refresh() }
  }
  const samePhone = (c: Cand) => !!match?.payer_phone && !!c.phone && c.phone.replace(/\D/g, '').slice(-9) === match.payer_phone.replace(/\D/g, '').slice(-9)

  return (
    <>
      <PageHead title="תשלומים" />
      <Help>
        כאן מופיעים התשלומים <b>שהגיעו מהאתר</b>: אימוץ וירטואלי, אימוץ במתנה, יום הולדת, ותרומות מדף התרומה הכללי, ההנצחות ותרומה לציוד
        כשמישהו לחץ באתר על כפתור התשלום רגע לפני. מי ששילם באותם דפים מקישור ששותף במקום אחר (פייסבוק, וואטסאפ) מופיע רק ב"כל התשלומים", עם הסימון "הגיע ממקום אחר".
        כשהמערכת לא יודעת לשייך תשלום לבד — הוא מופיע למעלה עם <b>"צריך שיוך"</b>, ובוחרים לאיזה אימוץ או מתנה הוא שייך.
      </Help>
      {money && (
        <div className="ad-cards">
          {PERIODS.map(([k, label]) => money[k] && (
            <div key={k} className="ad-card ok">
              <span className="ad-card-num">{shekel(money[k].site_sum)}</span>
              <span className="ad-card-label">נתרם מהאתר · {label}</span>
              <span className="ad-muted">{money[k].site_n} תשלומים{money[k].other_n ? ` · ועוד ${shekel(money[k].other_sum)} (${money[k].other_n}) מאותם דפים שהגיעו ממקום אחר` : ''}{money[k].unknown_n ? ` · ${shekel(money[k].unknown_sum)} (${money[k].unknown_n}) לפני 12.11, לא ידוע מאיפה` : ''}</span>
            </div>
          ))}
        </div>
      )}
      <div className="ad-filters">
        <button className={`ad-btn sm${all ? ' ghost' : ' primary'}`} onClick={() => setAll(false)}>מדפי האתר</button>
        <button className={`ad-btn sm${all ? ' primary' : ' ghost'}`} onClick={() => setAll(true)}>כל התשלומים מ-Grow (כולל תרומות כלליות)</button>
      </div>
      {!list ? <p>טוען…</p> : list.length === 0 ? <Empty>עדיין אין תשלומים.</Empty> : (
        <div className="ad-list">
          {list.map(p => (
            <div key={p.id} className={`ad-row${p.needs_review ? ' review' : ''}`}>
              <div className="ad-row-main">
                <b>{p.payer_name ?? '—'} · {shekel(p.sum)}</b>
                <span>{p.source_link === 'TEST' && <span className="ad-tag gray">🧪 בדיקה</span>}{KIND[p.kind] ?? p.kind}{DONATION_KINDS.includes(p.kind) && p.site_click === false ? ' · 🔗 הגיע ממקום אחר (לא מכפתור באתר)' : DONATION_KINDS.includes(p.kind) && p.site_click == null ? ' · ❔ לפני 12.11, לא ידוע מאיפה' : ''}{p.raw?.paymentDesc ? ` · ${p.raw.paymentDesc}` : ''}{p.raw?.transactionType ? ` · ${p.raw.transactionType}` : ''}{p.dogs?.name ? ` · ${p.dogs.name}` : ''} · {fmtDate(p.paid_at ?? p.created_at)}{p.asmachta ? ` · אסמכתא ${p.asmachta}` : ''}</span>
                <span className="ad-muted" dir="ltr">{[p.payer_phone, p.payer_email].filter(Boolean).join(' · ')}</span>
              </div>
              {p.receipt_url && <a className="ad-btn ghost sm" href={p.receipt_url} target="_blank" rel="noopener">🧾 קבלה</a>}
              {p.needs_review && (
                <div className="ad-row-actions">
                  <span className="ad-tag st-failed">צריך שיוך</span>
                  <button className="ad-btn primary sm" onClick={() => openMatch(p)}>🔗 שיוך</button>
                  <button className="ad-btn sm" onClick={() => asKind(p, 'donation')}>תרומה רגילה</button>
                </div>
              )}
            </div>
          ))}
        </div>
      )}
      {match && (
        <Modal title="למה שייך התשלום?" onClose={() => setMatch(null)}>
          <div className="ad-form">
            <p><b>{match.payer_name ?? '—'}</b> · {shekel(match.sum)} <span className="ad-muted" dir="ltr">{match.payer_phone}</span></p>
            {cands.sps.length + cands.gifts.length > 0 && (
              <>
                <h3>1. מישהו שמילא טופס באתר ומחכה לתשלום</h3>
                <p className="ad-hint">⭐ = אותו מספר טלפון</p>
                <div className="ad-list">
                  {[...cands.sps.map(c => ({ ...c, k: 'sp' })), ...cands.gifts.map(c => ({ ...c, k: 'g' }))]
                    .sort((a, b) => Number(samePhone(b)) - Number(samePhone(a)))
                    .map(c => (
                      <button key={c.k + c.id} className="ad-row clickable ad-pick" onClick={() => (c.k === 'sp' ? linkSp(c.id) : linkGift(c.id))}>
                        <span className="ad-row-main"><b>{samePhone(c) ? '⭐ ' : ''}{c.label}</b><span className="ad-muted">{c.sub} · <span dir="ltr">{c.phone}</span></span></span>
                        <span className="ad-btn primary sm">שיוך</span>
                      </button>
                    ))}
                </div>
              </>
            )}
            <h3>{cands.sps.length + cands.gifts.length > 0 ? '2. ' : ''}מאמץ וירטואלי חדש</h3>
            <div className="ad-grid2">
              <Field label="איזה כלב?">
                <select value={dogId} onChange={e => setDogId(e.target.value)}>
                  <option value="">— לבחירה —</option>
                  {dogs.map(d => <option key={d.id} value={d.id}>{d.name}</option>)}
                </select>
              </Field>
              <Field label="סכום חודשי">
                <select value={tier} onChange={e => setTier(Number(e.target.value))}>
                  {TIER_AMOUNTS.map(a => <option key={a} value={a}>{a} ₪</option>)}
                </select>
              </Field>
            </div>
            <div className="ad-form-actions">
              <button className="ad-btn primary" onClick={asVirtual}>➕ יצירת מאמץ חדש</button>
              <button className="ad-btn ghost" onClick={() => setMatch(null)}>ביטול</button>
            </div>
          </div>
        </Modal>
      )}
    </>
  )
}
