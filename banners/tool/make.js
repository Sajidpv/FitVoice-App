// Draws every banner at its exact size. Needs Playwright and the captures of
// capture_test.dart:  node banners/tool/make.js <captures> <out> [filter]
const { chromium } = require('playwright'), fs = require('fs'), path = require('path');
const [, , SRC, OUT, ONLY] = process.argv, ROOT = path.resolve(__dirname, '../..');
const C = { ink: '#14181F', chalk: '#F2F4F7', yellow: '#FFC629', yellowSpent: '#E3A600', blue: '#1F56D8', blueSpent: '#153C9C', green: '#17784A', greenSpent: '#0F5A36' };
const url = p => 'file://' + path.resolve(p), shot = n => url(`${SRC}/${n}.png`), fig = (n, f = 24) => url(`${SRC}/fig/${n}_${String(f).padStart(2, '0')}.png`);
const F = n => url(`${ROOT}/assets/fonts/${n}.ttf`);
const css = `
@font-face{font-family:BC;font-weight:700;src:url(${F('BarlowCondensed-700')})}@font-face{font-family:BC;font-weight:600;src:url(${F('BarlowCondensed-600')})}
@font-face{font-family:B;font-weight:500;src:url(${F('Barlow-500')})}@font-face{font-family:B;font-weight:600;src:url(${F('Barlow-600')})}
@font-face{font-family:ML;font-weight:100 900;font-stretch:75% 125%;src:url(${url(__dirname + '/fonts/anek-malayalam-malayalam-standard-normal.woff2')})}
*{box-sizing:border-box;margin:0}body{position:relative;overflow:hidden;font-family:B;font-weight:500;color:${C.ink};--u:1px}
.abs{position:absolute}.h{font-family:BC,ML;font-weight:700;letter-spacing:-.012em;line-height:.94;text-wrap:balance}.ml.h{font-family:ML,BC;font-stretch:75%;font-weight:800;line-height:1.16;letter-spacing:0}
.ml.s{font-family:ML,B;font-stretch:88%;line-height:1.45}.s{line-height:1.3;text-wrap:balance}
.n{font-family:BC;font-weight:700;line-height:.76;letter-spacing:-.03em}
.phone{position:absolute;background:${C.ink};overflow:hidden}.phone img{display:block;width:100%}`;
const flood = (a, b, h) => `<div class="abs" style="inset:0;background:${a}"></div><div class="abs" style="left:0;right:0;top:0;height:${h};background:${b}"></div>`;
const phone = (img, x, y, w, o = '') => `<div class="phone" style="left:${x}px;top:${y}px;width:${w}px;padding:${w * .026}px;border-radius:${w * .125}px;${o}"><div style="overflow:hidden;border-radius:${w * .1}px"><img src="${shot(img)}"></div></div>`;
const mark = (s, dark = C.ink, light = C.yellow) => `<svg width="${s}" height="${s}" viewBox="0 0 512 512"><circle cx="256" cy="256" r="256" fill="${light}"/><g fill="${dark}" transform="translate(256 256) scale(1.35) translate(-256 -256)"><rect x="99" y="246" width="314" height="19" rx="9"/><rect x="109" y="204" width="28" height="104" rx="10"/><rect x="145" y="171" width="29" height="170" rx="10"/><rect x="209" y="221" width="20" height="70" rx="7"/><rect x="246" y="191" width="20" height="130" rx="7"/><rect x="283" y="221" width="20" height="70" rx="7"/><rect x="338" y="171" width="29" height="170" rx="10"/><rect x="375" y="204" width="29" height="104" rx="10"/></g></svg>`;
const brand = (x, y, s, color, dark = C.ink, light = C.yellow) => `<div class="abs" style="left:${x}px;top:${y}px;display:flex;align-items:center;gap:${s * .3}px;color:${color}">${mark(s, dark, light)}<span class="h" style="font-size:${s * .86}px">FitVoice</span></div>`;
const h = (t, x, y, size, w, color, extra = '', ml = false) => `<div class="abs h ${ml ? 'ml' : ''}" style="left:${x}px;top:${y}px;width:${w}px;font-size:${size}px;color:${color};${extra}">${t}</div>`;
const s = (t, x, y, size, w, color, extra = '', ml = false) => `<div class="abs s ${ml ? 'ml' : ''}" style="left:${x}px;top:${y}px;width:${w}px;font-size:${size}px;color:${color};${extra}">${t}</div>`;
const pic = (src, x, y, w, extra = '') => `<img class="abs" src="${src}" style="left:${x}px;top:${y}px;width:${w}px;${extra}">`;
// Something said out loud: a bubble with its tail to the lower left.
const said = (t, x, y, size, bg, fg, ml = false) => `<div class="abs" style="left:${x}px;top:${y}px;background:${bg};color:${fg};padding:${size * .28}px ${size * .5}px ${size * .34}px;border-radius:${size * .42}px ${size * .42}px ${size * .42}px 0"><span class="h ${ml ? 'ml' : ''}" style="font-size:${size}px;white-space:nowrap">${t}</span></div>`;

const A = [];
const add = (file, w, hh, html) => A.push({ file, w, h: hh, html });

// ---- Google Play ------------------------------------------------------------
add('play-store/icon-512', 512, 512, `<img src="${url(ROOT + '/store/icon-512.png')}" style="width:512px">`);
add('play-store/feature-graphic-1024x500', 1024, 500, flood(C.yellow, C.yellowSpent, '232px') +
  h('Say it.<br>Train on.', 60, 92, 132, 560, C.ink) + s('Hands-free workouts that listen to you', 62, 352, 30, 440, C.ink, 'font-weight:600') +
  pic(fig('kbgoblet', 24), 612, 18, 352) + said('“Hold on”', 548, 60, 46, C.ink, C.chalk));

// Same eight screens for both stores: caption in the top fifth, app below.
const SCREENS = [
  ['1-hands-free', 'Say “hold on”. It pauses.', 'w_paused', C.yellow, C.yellowSpent, C.ink],
  ['2-timer', 'The whole screen is the timer', 'w_work', C.ink, C.ink, C.chalk],
  ['3-muscles', 'See which muscles work', 'exercise', C.blue, C.blueSpent, '#fff'],
  ['4-equipment', 'Nothing, dumbbells or a gym', 'equipment', C.yellow, C.yellowSpent, C.ink],
  ['5-plan', 'Plans fit what you have', 'plan', C.ink, C.ink, C.chalk],
  ['6-rank', 'Watch steady weeks add up', 'rank', C.green, C.greenSpent, '#fff'],
  ['7-today', 'Morning and evening, planned', 'today', C.blue, C.blueSpent, '#fff'],
  ['8-rest', 'Rest is counted for you', 'w_rest', C.yellow, C.yellowSpent, C.ink],
];
for (const [name, text, img, a, b, on] of SCREENS) {
  for (const [dir, w, hh] of [['play-store/phone-1080x1920', 1080, 1920], ['app-store/iphone-6.9-1320x2868', 1320, 2868]]) {
    const cap = hh * .19, pw = w * (hh > 2000 ? .86 : .80), px = (w - pw) / 2;
    add(`${dir}/${name}`, w, hh, flood(a, b, cap + (hh - cap) * .42 + 'px') +
      `<div class="abs h" style="left:${w * .07}px;right:${w * .07}px;top:0;height:${cap}px;display:flex;align-items:center;font-size:${w * .1}px;color:${on}">${text}</div>` + phone(img, px, cap, pw));
  }
}

// ---- Instagram carousel, 4:5 ------------------------------------------------
const W = 1080, H = 1350, c = 'social/instagram-carousel-1080x1350';
add(`${c}/1`, W, H, flood(C.yellow, C.yellowSpent, '47%') + h('Your hands<br>are busy.<br>Just say it.', 84, 86, 178, 920, C.ink) + pic(fig('kbswing', 24), 330, 566, 770) + said('“Hold on”', 84, 760, 74, C.ink, C.chalk) + brand(84, 1212, 66, C.ink, C.yellow, C.ink));
add(`${c}/2`, W, H, flood(C.yellow, C.yellow, '0') + h('It pauses.', 84, 86, 178, 900, C.ink) + phone('w_paused', 250, 330, 580));
add(`${c}/3`, W, H, flood(C.blue, C.blueSpent, '47%') + h('“Take a rest.”<br>It waits.', 84, 86, 160, 920, '#fff') + `<div class="abs n" style="left:60px;bottom:96px;font-size:640px;color:#fff">30</div>` + s('seconds, then it goes on by itself', 700, 1050, 44, 300, '#fff', 'font-weight:600'));
add(`${c}/4`, W, H, flood(C.chalk, C.chalk, '0') + h('Red works hardest.<br>Orange helps.', 84, 86, 132, 920, C.ink) + pic(fig('barbellrow', 24), 120, 340, 860));
add(`${c}/5`, W, H, flood(C.yellow, C.yellowSpent, '47%') + h('A gym.<br>Two dumbbells.<br>Nothing at all.', 84, 86, 150, 920, C.ink) + pic(fig('latpulldown', 24), 30, 560, 560) + pic(fig('pushup', 24), 480, 830, 570) + s('The plan changes to fit.', 560, 1190, 46, 440, C.ink, 'font-weight:600'));
add(`${c}/6`, W, H, flood(C.green, C.greenSpent, '47%') + h('Steady weeks<br>add up.', 84, 86, 160, 920, '#fff') + phone('rank', 250, 440, 580) );
add(`${c}/7`, W, H, flood(C.ink, C.ink, '0') + `<div class="abs" style="left:84px;top:92px">${mark(260)}</div>` + h('Put the phone<br>down. Train.', 84, 450, 172, 960, C.chalk, 'white-space:nowrap') + s('FitVoice for Android. Voice commands work without internet, and your health answers stay on your phone.', 84, 880, 46, 860, C.chalk));

// ---- Single posts -----------------------------------------------------------
const p = 'social/instagram-post-1080x1350';
add(`${p}/desk-break`, W, H, flood(C.blue, C.blueSpent, '47%') + h('Five minutes beside your desk', 84, 86, 170, 900, '#fff') + pic(fig('sitstand', 10), 270, 480, 780) + brand(84, 1212, 66, '#fff'));
add(`${p}/muscles`, W, H, flood(C.chalk, C.chalk, '0') + h('Know what<br>you train', 84, 86, 170, 900, C.ink) + pic(fig('benchpress', 24), 40, 450, 1000) + brand(84, 1212, 66, C.ink));
add(`${p}/voice`, W, H, flood(C.yellow, C.yellowSpent, '47%') + said('“Continue”', 84, 96, 150, C.ink, C.chalk) + pic(fig('boxing', 12), 300, 300, 760) + brand(84, 1212, 66, C.ink, C.yellow, C.ink) + h('No taps<br>between sets', 84, 420, 110, 420, C.ink));
add(`${p}/gym-or-home`, W, H, `<div class="abs" style="left:0;top:0;width:50%;height:100%;background:${C.yellow}"></div><div class="abs" style="right:0;top:0;width:50%;height:100%;background:${C.blue}"></div>` + h('Living<br>room', 64, 86, 170, 460, C.ink) + h('Gym', 604, 86, 170, 460, C.chalk) + pic(fig('lunge', 12), -110, 470, 720) + pic(fig('bike', 12), 540, 520, 560) + s('One app, one voice', 64, 1212, 50, 440, C.ink, 'font-weight:600') + brand(600, 1206, 60, C.chalk));
// Malayalam
const m = 'social/instagram-post-malayalam-1080x1350';
add(`${m}/kai-venda`, W, H, flood(C.yellow, C.yellowSpent, '47%') + h('ഫോൺ തൊടേണ്ട.<br>പറഞ്ഞാൽ മതി.', 84, 90, 132, 940, C.ink, 'white-space:nowrap', true) + pic(fig('kbswing', 24), 330, 566, 770) + said('“Hold on”', 84, 760, 74, C.ink, C.chalk) + brand(84, 1212, 66, C.ink, C.yellow, C.ink));
add(`${m}/office`, W, H, flood(C.blue, C.blueSpent, '47%') + h('ഓഫീസിൽ ഇരുന്ന് മടുത്തോ?<br>അഞ്ച് മിനിറ്റ് മതി.', 84, 90, 80, 940, '#fff', 'white-space:nowrap', true) + pic(fig('sitstand', 10), 270, 480, 780) + brand(84, 1212, 66, '#fff'));
add(`${m}/veedu-gym`, W, H, flood(C.ink, C.ink, '0') + h('വീട്ടിലായാലും<br>ജിമ്മിലായാലും', 84, 76, 138, 940, C.chalk, '', true) + phone('equipment', 270, 450, 540));

// ---- Stories and reel cover: words clear of Instagram's own buttons ---------
const st = 'social/story-1080x1920';
add(`${st}/1-say-it`, 1080, 1920, flood(C.yellow, C.yellowSpent, '47%') + h('Your hands<br>are busy.<br>Just say it.', 84, 270, 184, 920, C.ink) + pic(fig('kbswing', 24), 290, 800, 860) + said('“Hold on”', 84, 980, 80, C.ink, C.chalk));
add(`${st}/2-timer`, 1080, 1920, flood(C.blue, C.blueSpent, '47%') + h('The whole screen is the timer', 84, 270, 170, 900, '#fff') + `<div class="abs n" style="left:60px;top:880px;font-size:900px;color:#fff">15</div>`);
add(`${st}/3-malayalam`, 1080, 1920, flood(C.yellow, C.yellowSpent, '47%') + h('ഫോൺ തൊടേണ്ട.<br>പറഞ്ഞാൽ മതി.', 84, 290, 132, 940, C.ink, 'white-space:nowrap', true) + pic(fig('kbgoblet', 24), 130, 560, 820));

// ---- Everything else --------------------------------------------------------
const wide = (w, hh, u) => flood(C.yellow, C.yellowSpent, '46%') + h('Your hands<br>are busy.<br>Just say it.', 70 * u, 60 * u, 142 * u, 700 * u, C.ink) + pic(fig('kbswing', 24), w - hh * 1.02, hh * .02, hh * .98) + said('“Hold on”', w - hh * .46, hh * .44, 46 * u, C.ink, C.chalk) + brand(70 * u, hh - 104 * u, 58 * u, C.ink, C.yellow, C.ink);
add('social/link-preview-1200x630', 1200, 630, wide(1200, 630, 1));
add('social/x-linkedin-1600x900', 1600, 900, wide(1600, 900, 1.42));
add('social/youtube-thumbnail-1280x720', 1280, 720, wide(1280, 720, 1.13));
add('social/facebook-cover-1640x624', 1640, 624, flood(C.yellow, C.yellowSpent, '46%') + h('Your hands are busy.<br>Just say it.', 330, 110, 124, 900, C.ink, 'white-space:nowrap') + pic(fig('kbswing', 24), 1050, 10, 610) + `<div class="abs" style="left:330px;top:410px">${mark(96, C.yellow, C.ink)}</div>`);
add('social/profile-picture-1080', 1080, 1080, `<div class="abs" style="inset:0;background:${C.ink}"></div><div class="abs" style="left:140px;top:140px">${mark(800)}</div>`);

module.exports = { C, css, flood, mark, fig, url };
if (require.main === module) (async () => {
  const b = await chromium.launch(), pg = await b.newPage();
  for (const a of A.filter(a => !ONLY || a.file.includes(ONLY))) {
    await pg.setViewportSize({ width: a.w, height: a.h });
    const f = path.join(SRC, '_page.html');
    fs.writeFileSync(f, `<!doctype html><meta charset="utf-8"><style>${css}body{width:${a.w}px;height:${a.h}px}</style><body>${a.html}</body>`);
    await pg.goto(url(f)); await pg.evaluate(() => Promise.all([document.fonts.ready, ...[...document.images].map(i => i.decode().catch(() => console.log('missing', i.src)))]));
    const o = path.join(OUT, a.file + '.png'); fs.mkdirSync(path.dirname(o), { recursive: true });
    await pg.screenshot({ path: o });
  }
  await b.close(); console.log(A.length, 'banners');
})();
