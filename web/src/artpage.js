// tNetKit web – trang Blog (/blog, /en/blog), chuyên mục (/blog/cat/<chủ đề>, /en/blog/cat/<topic>) và từng bài (/blog/<slug>, /en/blog/<slug>).
// Nội dung ở articles.js; khung (head, thanh đầu, chân trang, mã chèn quản trị, khu vực chèn) dùng chung shell() của page.js.
import { ic } from './icons.js';
import { T, SITE, INTRO_URL, INTRO_URL_EN, esc, shell, zoneHtml, ogImg } from './page.js';
import { TOPICS, ARTICLES, ART_UI, ART_DATE, articleById, artPath, topicPath, topicById, toolPath } from './articles.js';

const ORG = { '@type': 'Organization', '@id': 'https://www.tinsoftware.net/#org', name: 'tinsoftware', url: 'https://tinsoftware.net', logo: { '@type': 'ImageObject', url: SITE + '/icon-192.png' } };
const TAIL = '<script type="module" src="/nav.js"></script>';
const ld = (g) => JSON.stringify({ '@context': 'https://schema.org', '@graph': g }).replace(/</g, '\\u003c');
const fmtDate = (d, L) => { const [y, m, dd] = d.split('-'); return L === 'en' ? `${y}-${m}-${dd}` : `${dd}/${m}/${y}`; };

/** một khối nội dung: chuỗi = đoạn · mảng = danh sách · { ol } · { code } · { tip } · { table } (hàng đầu = tiêu đề cột) */
function block(b) {
  if (typeof b === 'string') return `<p>${esc(b)}</p>`;
  if (Array.isArray(b)) return `<ul>${b.map((x) => (typeof x === 'string' ? `<li>${esc(x)}</li>` : x.code ? `<li class="cl"><pre><code>${esc(x.code)}</code></pre></li>` : '')).join('')}</ul>`;
  if (b.ol) return `<ol class="steps">${b.ol.map((x) => `<li>${esc(x)}</li>`).join('')}</ol>`;
  if (b.code) return `<pre><code>${esc(b.code)}</code></pre>`;
  if (b.tip) return `<p class="tip">${ic('info')}<span>${esc(b.tip)}</span></p>`;
  if (b.table) { const [hd, ...rows] = b.table; return `<div class="scroll atbl"><table><thead><tr>${hd.map((x) => `<th scope="col">${esc(x)}</th>`).join('')}</tr></thead><tbody>${rows.map((r) => `<tr>${r.map((x, i) => `<td${hd[i] ? ` data-l="${esc(hd[i])}"` : ''}>${esc(x)}</td>`).join('')}</tr>`).join('')}</tbody></table></div>`; }
  return '';
}
/** danh sách mảng có { code } bên trong: tách thành đoạn + khối mã (đọc dễ hơn danh sách) */
function sectionHtml([h, ...blocks], i) {
  const body = blocks.map((b) => (Array.isArray(b) && b.some((x) => typeof x !== 'string') ? b.map((x) => block(x)).join('') : block(b))).join('');
  return `<section class="asec" id="m${i + 1}"><h2>${esc(h)}</h2>${body}</section>`;
}
/** JSON-LD HowTo: phần đầu tiên có các bước { ol } (bài hướng dẫn) – mỗi bài tối đa một HowTo, bước trỏ về đúng phần */
export function howTo(c, canon, L) {
  const i = c.s.findIndex(([, ...b]) => b.some((x) => x && Array.isArray(x.ol)));
  if (i < 0) return null;
  const [h, ...b] = c.s[i], ol = b.find((x) => x && Array.isArray(x.ol)).ol;
  return { '@type': 'HowTo', '@id': canon + '#howto', name: h, inLanguage: L, url: canon + '#m' + (i + 1),
    step: ol.map((x, k) => ({ '@type': 'HowToStep', position: k + 1, text: x, url: canon + '#m' + (i + 1) })) };
}
const card = (a, L) => `<a class="acard" href="${artPath(L, a)}"><h3>${ic(a.icon)}<span>${esc(a[L].name)}</span></h3><p>${esc(a[L].desc)}</p></a>`;
const topicName = (id, L) => (topicById(id) || TOPICS[0])[L][0];
const chips = (L, cur = null) => `<nav class="tchips">${TOPICS.map((tp) => `<a href="${topicPath(L, tp)}"${tp === cur ? ' aria-current="page"' : ''}>${ic(tp.icon)}<span>${esc(tp[L][0])}</span></a>`).join('')}</nav>`;
const deskBox = (t, u, L, intro) => `<section class="box desk"><h2>${ic('laptop')}${esc(t.deskH)}</h2><ul>${t.desk.map((x) => '<li>' + esc(x) + '</li>').join('')}</ul>
<div class="row"><a class="btn pri" href="${L === 'en' ? '/en' : '/'}">${ic('globe')}<span>${esc(u.tryWeb)}</span></a><a class="btn" href="${intro}">${ic('download')}<span>${esc(t.deskBtn)}</span></a></div></section>`;

/** trang Bài viết: các chủ đề, mỗi chủ đề lưới thẻ bài */
export function renderHub(lang, basic = {}, zones = null) {
  const L = lang === 'en' ? 'en' : 'vi', t = T[L], u = ART_UI[L];
  const canon = SITE + artPath(L);
  const intro = L === 'en' ? INTRO_URL_EN : INTRO_URL;
  const g = [
    ORG,
    { '@type': 'CollectionPage', '@id': canon + '#page', url: canon, name: u.hubTitle, description: u.hubDesc, inLanguage: L, publisher: { '@id': ORG['@id'] },
      mainEntity: { '@type': 'ItemList', itemListElement: ARTICLES.map((a, i) => ({ '@type': 'ListItem', position: i + 1, url: SITE + artPath(L, a), name: a[L].title })) } },
    { '@type': 'BreadcrumbList', itemListElement: [
      { '@type': 'ListItem', position: 1, name: 'tNetKit', item: intro },
      { '@type': 'ListItem', position: 2, name: 'tNetKit ' + t.sub, item: SITE + (L === 'en' ? '/en' : '/') },
      { '@type': 'ListItem', position: 3, name: u.hub, item: canon }] },
  ];
  const topics = TOPICS.map((tp) => `<section class="atopic" id="${tp.id}"><h2>${ic(tp.icon)}<a href="${topicPath(L, tp)}">${esc(tp[L][0])}</a></h2><p class="lead">${esc(tp[L][1])}</p>
<div class="agrid">${ARTICLES.filter((a) => a.topic === tp.id).map((a) => card(a, L)).join('')}</div></section>`).join('');
  const main = `<nav class="bc"><a href="${L === 'en' ? '/en' : '/'}">tNetKit ${esc(t.sub)}</a> › <span>${esc(u.hub)}</span></nav>
<h1>${esc(u.hubH1)}</h1><p class="lead">${esc(u.hubLead)}</p>
${chips(L)}${zoneHtml(zones, 'top')}
${topics}${zoneHtml(zones, 'mid')}
${deskBox(t, u, L, intro)}`;
  return shell({ t, title: u.hubTitle, desc: u.hubDesc, canon, alt: { vi: SITE + artPath('vi'), en: SITE + artPath('en') }, img: ogImg(basic, L),
    ld: ld(g), other: artPath(L === 'en' ? 'vi' : 'en'), main, mainCls: 'art', basic, zones, tail: TAIL });
}

/** trang chuyên mục: các bài của một chủ đề */
export function renderTopic(lang, tp, basic = {}, zones = null) {
  const L = lang === 'en' ? 'en' : 'vi', t = T[L], u = ART_UI[L];
  const canon = SITE + topicPath(L, tp);
  const intro = L === 'en' ? INTRO_URL_EN : INTRO_URL;
  const home = L === 'en' ? '/en' : '/';
  const list = ARTICLES.filter((a) => a.topic === tp.id);
  const title = u.topicTitle.replace('{t}', tp[L][0]);
  let desc = `${tp[L][1]} ${list.map((a) => a[L].name).join(' · ')}`;
  if (desc.length > 165) desc = desc.slice(0, 162).replace(/\s+\S*$/, '') + '…';
  const g = [
    ORG,
    { '@type': 'CollectionPage', '@id': canon + '#page', url: canon, name: title, description: desc, inLanguage: L, publisher: { '@id': ORG['@id'] },
      mainEntity: { '@type': 'ItemList', itemListElement: list.map((a, i) => ({ '@type': 'ListItem', position: i + 1, url: SITE + artPath(L, a), name: a[L].title })) } },
    { '@type': 'BreadcrumbList', itemListElement: [
      { '@type': 'ListItem', position: 1, name: 'tNetKit ' + t.sub, item: SITE + home },
      { '@type': 'ListItem', position: 2, name: u.hub, item: SITE + artPath(L) },
      { '@type': 'ListItem', position: 3, name: tp[L][0], item: canon }] },
  ];
  const main = `<nav class="bc"><a href="${home}">tNetKit ${esc(t.sub)}</a> › <a href="${artPath(L)}">${esc(u.hub)}</a> › <span>${esc(tp[L][0])}</span></nav>
<h1>${ic(tp.icon)} ${esc(tp[L][0])}</h1><p class="lead">${esc(tp[L][1])}</p>${zoneHtml(zones, 'top')}
<div class="agrid">${list.map((a) => card(a, L)).join('')}</div>${zoneHtml(zones, 'mid')}
<section class="arel"><h2>${esc(u.others)}</h2>${chips(L, tp)}</section>
${deskBox(t, u, L, intro)}`;
  return shell({ t, title, desc, canon, alt: { vi: SITE + topicPath('vi', tp), en: SITE + topicPath('en', tp) }, img: ogImg(basic, L),
    ld: ld(g), other: topicPath(L === 'en' ? 'vi' : 'en', tp), main, mainCls: 'art', basic, zones, tail: TAIL });
}

/** trang một bài */
export function renderArticle(lang, a, basic = {}, zones = null) {
  const L = lang === 'en' ? 'en' : 'vi', t = T[L], u = ART_UI[L], c = a[L];
  const canon = SITE + artPath(L, a);
  const intro = L === 'en' ? INTRO_URL_EN : INTRO_URL;
  const home = L === 'en' ? '/en' : '/';
  const date = a.date || ART_DATE, upd = a.upd || date;
  const img = ogImg(basic, L);
  const g = [
    ORG,
    { '@type': 'TechArticle', '@id': canon + '#article', headline: c.title, name: c.name, description: c.desc, inLanguage: L, url: canon, image: img,
      datePublished: date, dateModified: upd, author: { '@id': ORG['@id'] }, publisher: { '@id': ORG['@id'] }, mainEntityOfPage: canon,
      articleSection: topicName(a.topic, L),
      about: { '@type': 'SoftwareApplication', name: 'tNetKit', url: intro, applicationCategory: 'UtilitiesApplication', applicationSubCategory: 'Network tools', operatingSystem: 'Windows, macOS, Linux, Web' } },
    { '@type': 'FAQPage', '@id': canon + '#faq', mainEntity: c.faq.map(([q, x]) => ({ '@type': 'Question', name: q, acceptedAnswer: { '@type': 'Answer', text: x } })) },
    { '@type': 'BreadcrumbList', itemListElement: [
      { '@type': 'ListItem', position: 1, name: 'tNetKit ' + t.sub, item: SITE + home },
      { '@type': 'ListItem', position: 2, name: u.hub, item: SITE + artPath(L) },
      { '@type': 'ListItem', position: 3, name: c.name, item: canon }] },
  ];
  const ht = howTo(c, canon, L);
  if (ht) g.push(ht);
  const rel = (a.rel || []).map(articleById).filter(Boolean);
  const more = ARTICLES.filter((x) => x.topic === a.topic && x !== a && !rel.includes(x));
  const btns = `${a.web ? `<a class="btn pri" href="${toolPath(L, a)}">${ic('globe')}<span>${esc(u.tryWeb)}</span></a>` : ''}<a class="btn${a.web ? '' : ' pri'}" href="${intro}">${ic('download')}<span>${esc(u.desk)}</span></a>`;
  const main = `<nav class="bc"><a href="${home}">tNetKit ${esc(t.sub)}</a> › <a href="${artPath(L)}">${esc(u.hub)}</a> › <a href="${topicPath(L, topicById(a.topic))}">${esc(topicName(a.topic, L))}</a></nav>
<article><h1>${esc(c.title)}</h1><p class="lead">${esc(c.lead)}</p>
<p class="ameta">${ic('calendar')}<span>${esc(u.upd)} <time datetime="${upd}">${fmtDate(upd, L)}</time></span><span class="tag ${a.web ? 'web' : 'pc'}">${esc(a.web ? u.tagWeb : u.tagPc)}</span></p>${zoneHtml(zones, 'top')}
<nav class="toc box"><b>${esc(u.toc)}</b><ol>${c.s.map(([h], i) => `<li><a href="#m${i + 1}">${esc(h)}</a></li>`).join('')}<li><a href="#hoi-dap">${esc(u.faq)}</a></li></ol></nav>
${c.s.map(sectionHtml).join('')}
<aside class="box cta"><h2>${ic('laptop')}${esc(u.doH)}</h2><p>${esc(c.cta)}</p><p class="note">${esc(a.web ? u.webOk : u.deskOnly)}</p><div class="row">${btns}</div></aside>${zoneHtml(zones, 'mid')}
<section class="faq" id="hoi-dap"><h2>${esc(u.faq)}</h2>${c.faq.map(([q, x]) => `<details class="box" open><summary>${esc(q)}</summary><p>${esc(x)}</p></details>`).join('')}</section></article>
${rel.length ? `<section class="arel"><h2>${esc(u.related)}</h2><div class="agrid">${rel.map((x) => card(x, L)).join('')}</div></section>` : ''}
${more.length ? `<section class="arel"><h2>${esc(u.more)}</h2><ul>${more.map((x) => `<li><a href="${artPath(L, x)}">${esc(x[L].name)}</a></li>`).join('')}</ul></section>` : ''}
<p><a class="btn sm" href="${artPath(L)}">${ic('book-open')}<span>${esc(u.all)}</span></a></p>`;
  return shell({ t, title: c.title.length <= 58 ? `${c.title} | tNetKit` : c.title, desc: c.desc, canon, alt: { vi: SITE + artPath('vi', a), en: SITE + artPath('en', a) }, img, ogType: 'article',
    ld: ld(g), other: artPath(L === 'en' ? 'vi' : 'en', a), main, mainCls: 'art', basic, zones, tail: TAIL });
}
