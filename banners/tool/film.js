// Films, frame by frame: node banners/tool/film.js <captures> <work> <name>
const { chromium } = require('playwright'), fs = require('fs'), path = require('path');
const [, , SRC, WORK, NAME] = process.argv, { C, css, mark, url } = require('./make.js');
const FPS = 30, n = s => fs.readdirSync(`${SRC}/film`).filter(f => f.startsWith(s + '_')).length;
const count = Object.fromEntries('abcdef'.split('').map(s => [s, n(s)]));
const film = (s, i) => url(`${SRC}/film/${s}_${String(Math.min(count[s] - 1, Math.max(0, Math.round(i)))).padStart(4, '0')}.png`);
const fig = (f, i) => url(`${SRC}/fig/${f}_${String(((Math.round(i) % 48) + 48) % 48).padStart(2, '0')}.png`);
const ease = x => x <= 0 ? 0 : x >= 1 ? 1 : 1 - Math.pow(1 - x, 3), pop = x => x <= 0 ? 0 : x >= 1 ? 1 : 1 + 2.2 * Math.pow(x - 1, 3) + 1.2 * Math.pow(x - 1, 2);
const SIZE = { reel: [1080, 1920], feed: [1080, 1350], promo: [1920, 1080], preview: [886, 1920] }[NAME], [W, H] = SIZE, wide = W > H;
const flood = (a, b, p) => `<div class="abs" style="inset:0;background:${a}"></div><div class="abs" style="left:0;right:0;top:0;height:${p * 100}%;background:${b}"></div>`;
const top = NAME === 'reel' ? 250 : 84, U = NAME === 'promo' ? .9 : 1;
const head = (t, color, x = 1, size = 172) => `<div class="abs h" style="left:${wide ? 120 : 84}px;top:${wide ? 250 : top}px;width:${wide ? 860 : 930}px;font-size:${size * U}px;color:${color};transform:translateY(${(1 - ease(x)) * 60}px);opacity:${ease(x)}">${t}</div>`;
const said = (t, x, bg = C.ink, fg = C.chalk, y) => x <= 0 ? '' : `<div class="abs" style="left:${wide ? 120 : 84}px;top:${y}px;transform-origin:0 100%;transform:scale(${pop(x)});background:${bg};color:${fg};padding:26px 48px 34px;border-radius:40px 40px 40px 0"><span class="h" style="font-size:${wide ? 104 : 100}px;white-space:nowrap">${t}</span></div>`;
const phone = (src, x) => { const w = wide ? 470 : NAME === 'feed' ? 540 : 700, l = wide ? 1210 : (W - w) / 2, y = wide ? 40 : NAME === 'feed' ? 410 : 640;
  return `<div class="phone" style="left:${l}px;top:${y + (1 - ease(x)) * 200}px;width:${w}px;padding:${w * .026}px;border-radius:${w * .125}px;box-shadow:0 0 0 3px rgba(255,255,255,.14)"><div style="overflow:hidden;border-radius:${w * .1}px"><img src="${src}"></div></div>`; };
const RATIO = { barbellrow: 1200 / 1100, benchpress: 1100 / 1500, latpulldown: 1400 / 1100, kbswing: 1 };
const person = (src, w0) => { const r = RATIO[src.match(/fig\/(\w+)_/)[1]], room = wide ? H - 40 : NAME === 'feed' ? 860 : 1180, w = Math.min(w0, room / r), y = H - w * r - (wide ? 10 : NAME === 'reel' ? 230 : 24); return `<img class="abs" src="${src}" style="left:${wide ? 860 : (W - w) / 2 + 60}px;top:${y}px;width:${w}px">`; };

// Each scene: seconds, and what it looks like at time t with k from 0 to 1.
const S = NAME === 'preview' ? [
  [count.a / FPS, t => full(film('a', t * FPS))],
  [count.b / FPS, t => full(film('b', t * FPS), t > .7 ? ['“Hold on”', (t - .7) * 4] : 0)],
  [count.c / FPS, t => full(film('c', t * FPS), t < .9 ? ['“Hold on”', 1] : t > 1.4 ? ['“Continue”', (t - 1.4) * 4] : 0)],
  [count.d / FPS, t => full(film('d', t * FPS), t < .9 ? ['“Continue”', 1] : 0)],
  [count.e / FPS, t => full(film('e', t * FPS))],
  [count.f / FPS, t => full(film('f', t * FPS))],
] : [
  [2.4, (t, k) => flood(C.yellow, C.yellowSpent, k) + person(fig('kbswing', 24 + t * 26), wide ? 1000 : NAME === 'feed' ? 840 : 1060) + head('Your hands<br>are busy.', C.ink, .35 + t * 2.5)],
  [1.5, (t, k) => flood(C.yellow, C.yellowSpent, k) + person(fig('kbswing', 24 + (2.4 + t) * 26), wide ? 1000 : NAME === 'feed' ? 840 : 1060) + head('Just say it.', C.ink, .35 + t * 3, 190)],
  [1.1, t => flood(C.chalk, C.chalk, 0) + phone(film('b', 12 + t * FPS), .3 + t * 3) + said('“Hold on”', (t - .35) * 4, C.ink, C.chalk, wide ? 420 : top)],
  [1.9, t => flood(C.chalk, C.chalk, 0) + phone(film('c', 2 + t * FPS), 1) + (t < 1.1 ? head('It pauses.', C.ink, .4 + t * 4) : said('“Continue”', (t - 1.1) * 4, C.ink, C.chalk, wide ? 420 : top))],
  [1.7, t => flood(C.chalk, C.chalk, 0) + phone(film('d', 4 + t * FPS), 1) + head('It goes on.', C.ink, .4 + t * 4)],
  [2.6, (t, k) => flood(C.blue, C.blueSpent, k) + phone(film('e', 95 + t * FPS), .3 + t * 3) + head('Rest is<br>counted.', '#fff', .3 + t * 3, 150)],
  [2.7, t => { const i = Math.min(2, Math.floor(t / .9)), f = ['barbellrow', 'benchpress', 'latpulldown'][i]; return flood(C.chalk, C.chalk, 0) + person(fig(f, t * 30), wide ? 900 : [800, 940, 700][i]) + head('Red works<br>hardest.', C.ink, .5 + t * 3, 150); }],
  [2.6, (t, k) => flood(C.green, C.greenSpent, k) + phone(film('f', t * 46), .3 + t * 3) + head('Steady weeks<br>add up.', '#fff', .3 + t * 3, 140)],
  [2.6, t => flood(C.ink, C.ink, 0) + `<div class="abs" style="left:${wide ? 120 : 84}px;top:${wide ? 190 : H * .27}px;transform:scale(${.8 + .2 * ease(t * 3)});transform-origin:0 50%">${mark(240)}</div><div class="abs h" style="left:${wide ? 120 : 84}px;top:${(wide ? 190 : H * .27) + 290}px;font-size:${wide ? 190 : 180}px;color:${C.chalk};white-space:nowrap">FitVoice</div><div class="abs s" style="left:${wide ? 126 : 88}px;top:${(wide ? 190 : H * .27) + 500}px;width:860px;font-size:50px;color:${C.chalk};opacity:${ease(t * 3 - .6)}">Hands-free workouts that listen to you</div>`],
];
function full(src, say) { return `<img class="abs" src="${src}" style="left:0;top:0;width:${W}px">` + (say ? `<div class="abs" style="left:48px;top:${H * .37}px;transform-origin:0 100%;transform:scale(${pop(say[1])});background:${C.chalk};color:${C.ink};padding:16px 32px 22px;border-radius:30px 30px 30px 0"><span class="h" style="font-size:72px">${say[0]}</span></div>` : ''); }

(async () => {
  const dir = path.join(WORK, NAME); fs.rmSync(dir, { recursive: true, force: true }); fs.mkdirSync(dir, { recursive: true });
  const b = await chromium.launch(), pg = await b.newPage({ viewport: { width: W, height: H } });
  fs.writeFileSync(`${WORK}/_${NAME}.html`, `<!doctype html><meta charset="utf-8"><style>${css}body{width:${W}px;height:${H}px}</style><body><div id="s"></div></body>`);
  await pg.goto(url(`${WORK}/_${NAME}.html`));
  let i = 0; const starts = [];
  for (const [sec, draw] of S) {
    starts.push(+(i / FPS).toFixed(2));
    for (let j = 0, m = Math.round(sec * FPS); j < m; j++) {
      await pg.evaluate(async h => { const d = document.createElement('div'); d.innerHTML = h; await Promise.all([...d.querySelectorAll('img')].map(x => x.decode())); document.getElementById('s').replaceChildren(d); await document.fonts.ready; }, draw(j / FPS, j / m));
      await pg.screenshot({ path: `${dir}/${String(i++).padStart(4, '0')}.jpg`, quality: 94, type: 'jpeg' });
    }
  }
  await b.close(); console.log(NAME, i / FPS, 's', JSON.stringify(starts));
})();
