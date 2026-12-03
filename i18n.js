// Langues de MargeTrack et des pages « Sites » : le texte est écrit en français dans les pages,
// puis remplacé par la traduction du dictionnaire /i18n/<langue>.js (une phrase connue = une traduction).
// Langue : celle du site (menu de langue de Code & Chaos), sauf si le visiteur en choisit une autre dans les paramètres de MargeTrack.
(() => {
  const CODES = ['fr', 'en', 'es', 'de', 'it', 'pt', 'nl', 'pl', 'ru', 'tr', 'ja', 'zh', 'ko'];
  const NOMS = { fr: 'Français', en: 'English', es: 'Español', de: 'Deutsch', it: 'Italiano', pt: 'Português', nl: 'Nederlands', pl: 'Polski', ru: 'Русский', tr: 'Türkçe', ja: '日本語', zh: '中文（简体）', ko: '한국어' };
  const LOC = { fr: 'fr-FR', en: 'en-GB', es: 'es-ES', de: 'de-DE', it: 'it-IT', pt: 'pt-BR', nl: 'nl-NL', pl: 'pl-PL', ru: 'ru-RU', tr: 'tr-TR', ja: 'ja-JP', zh: 'zh-CN', ko: 'ko-KR' };
  const lire = k => { try { return localStorage.getItem(k) || ''; } catch { return ''; } };
  const navigateur = navigator.languages.map(l => l.slice(0, 2)).find(l => CODES.includes(l)) || 'en';
  const site = CODES.includes(lire('langue')) ? lire('langue') : navigateur;
  const choix = window.I18N_CLE ? lire(window.I18N_CLE) : '';
  const lang = CODES.includes(choix) ? choix : site;
  document.documentElement.lang = lang;
  if (lang !== 'fr') document.write('<script src="/i18n/' + lang + '.js?1"><\/script>');

  let exact = null, motifs = null, retour = null;
  const prepare = () => {
    if (exact) return;
    exact = window.I18N_DICT || {};
    const lit = s => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
    motifs = Object.keys(exact).filter(k => /\{\d\}/.test(k)).sort((a, b) => b.length - a.length).map(k => {
      const parts = k.split(/\{\d\}/), idx = [...k.matchAll(/\{(\d)\}/g)].map(m => +m[1]);
      return { re: new RegExp('^' + parts.map(lit).join('(.+?)') + '$', 's'), idx, to: exact[k] };
    });
  };
  const t = fr => {
    if (lang === 'fr' || typeof fr !== 'string' || !fr) return fr;
    prepare();
    const e = exact[fr];
    if (e !== undefined) return e;
    for (const m of motifs) {
      const r = m.re.exec(fr);
      if (r) return m.to.replace(/\{(\d)\}/g, (_, n) => { const g = r[m.idx.indexOf(+n) + 1]; return g === undefined ? '' : g; });
    }
    return fr;
  };
  // Retrouve le texte français d'un mot traduit (pour les listes où l'on écrit en toutes lettres).
  const back = txt => {
    if (lang === 'fr') return txt;
    prepare();
    if (!retour) { retour = {}; for (const [k, v] of Object.entries(exact)) if (!/\{\d\}/.test(k)) retour[v.toLowerCase()] = k; }
    return retour[String(txt).trim().toLowerCase()] ?? txt;
  };

  const ATTRS = ['placeholder', 'title', 'aria-label', 'data-tip', 'alt'];
  const saute = n => { const p = n.nodeType === 3 ? n.parentElement : n; return !p || p.closest('[translate=no],script,style,textarea,datalist'); };
  const texte = n => {
    const d = n.data;
    if (n.__tr === d) return;
    const m = /^(\s*)([\s\S]*?)(\s*)$/.exec(d);
    if (!m[2] || saute(n)) return;
    const r = t(m[2]);
    if (r !== m[2]) { n.__tr = m[1] + r + m[3]; n.data = n.__tr; }
  };
  const element = el => {
    if (el.closest && el.closest('[translate=no]')) return;
    for (const a of ATTRS) {
      if (!el.hasAttribute || !el.hasAttribute(a)) continue;
      const v = el.getAttribute(a), mark = '__' + a;
      if (el[mark] === v) continue;
      const r = t(v);
      if (r !== v) { el.setAttribute(a, r); el[mark] = r; }
    }
  };
  const parcourir = racine => {
    if (!racine) return;
    if (racine.nodeType === 3) return texte(racine);
    if (racine.nodeType !== 1) return;
    element(racine);
    const w = document.createTreeWalker(racine, NodeFilter.SHOW_ELEMENT | NodeFilter.SHOW_TEXT);
    for (let n = w.nextNode(); n; n = w.nextNode()) n.nodeType === 3 ? texte(n) : element(n);
  };
  const appliquer = () => { if (lang !== 'fr' && document.body) parcourir(document.body); };
  let attente = false;
  const obs = new MutationObserver(() => {
    if (attente) return;
    attente = true;
    queueMicrotask(() => { attente = false; obs.disconnect(); appliquer(); suivre(); });
  });
  const suivre = () => obs.observe(document.body, { subtree: true, childList: true, characterData: true, attributes: true, attributeFilter: ATTRS });
  const demarrer = () => { appliquer(); suivre(); };
  if (lang !== 'fr') document.readyState === 'loading' ? document.addEventListener('DOMContentLoaded', demarrer) : demarrer();

  window.i18n = { lang, site, loc: LOC[lang], codes: CODES, noms: NOMS, locDe: c => LOC[c], t, back, appliquer };
})();
