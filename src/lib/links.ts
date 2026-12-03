// Fixed external links (same values as the static site). site_settings.links holds the Grow link the checkout
// edge function redirects to — keep the two in sync if a link changes.
// 3.12: Grow's new-format pages (old ones close 31.12). DONATE_URL = the site-only page "תרומה דרך האתר" (never share it
// elsewhere: every payment on it counts as from the site). The nonprofit's short link donation.lives-of-others.org/truma is theirs.
export const DONATE_URL = 'https://pay.grow.link/NzMwNzY~20980104632a0d4e630d7d637777673c-NDQwMjY4MA'
export const GROW_VIRTUAL = 'https://pay.grow.link/NzMwNzY~ac376da235f2d6deca70a5c886972cb9-NDQwMjcwOA'
export const GROW_GIFT = 'https://pay.grow.link/NzMwNzY~01b095e81b5f75459aa4788a8cc1295a-NDQwMjcwNQ'
export const GROW_BIRTHDAY = 'https://pay.grow.link/NzMwNzY~5d59ea1410f1b724c2d2316235e4128a-NDQwMjcwMA'
export const GROW_TEST = 'https://pay.grow.link/NzMwNzY~1a8d3546fba920c68778e798837dbd74-NDQwMjY5Mg' // 1/2/3 ₪ test page
export const isTestMode = () => {
  try {
    const q = new URLSearchParams(location.search).get('test')
    if (q === '1') sessionStorage.setItem('loo-test', '1')
    if (q === '0') sessionStorage.removeItem('loo-test')
    return sessionStorage.getItem('loo-test') === '1'
  } catch { return false }
}
// Home "לתרומת שק אוכל – 180 ₪" button: fallback only. The real Grow pages (Hebrew + English) are set in
// admin → תוכן האתר → קישורי תשלום (site_settings.links.grow_food / grow_food_en).
export const FOOD_SACK_URL = DONATE_URL
export const GROW_ITEMS = 'https://pay.grow.link/d11531631a4771ca56c52465ec53819b-MzE0NDM5Nw'
export const WA_ADOPT = '972528296622' // ברי
export const WA_TALI = '972546881116'  // טלי
export const wa = (num: string, text: string) => `https://wa.me/${num}?text=${encodeURIComponent(text)}`
