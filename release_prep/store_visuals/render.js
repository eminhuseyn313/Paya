#!/usr/bin/env node
// Paya store screenshot renderer.
//   node render.js                    -> all 10 slides x en,az,tr  (iPhone 6.9", 1320x2868) + contact sheet
//   node render.js --lang en          -> one language
//   node render.js --only 01_home     -> one slide
//   node render.js --ipad             -> iPad 13" (2064x2752), captures from captures/ipad/
//   node render.js --no-sheet         -> skip the listing contact sheet
// Real captures: captures/<id>.png  (or captures/<lang>/<id>.png for a localised UI). Missing = PLACEHOLDER SCREEN.
const http = require('http'), fs = require('fs'), path = require('path');
let chromium;
try { ({ chromium } = require('playwright')); }
catch (e) {
  try { ({ chromium } = require(require('child_process').execSync('npm root -g').toString().trim() + '/playwright')); }
  catch (e2) { console.error('Playwright not found. Run: npm install playwright && npx playwright install chromium'); process.exit(1); }
}
const here = __dirname;
const repoRoot = path.resolve(here, '../../..');
const arg = n => { const i = process.argv.indexOf('--' + n); return i < 0 ? null : (process.argv[i + 1] && !process.argv[i + 1].startsWith('--') ? process.argv[i + 1] : true); };
const langs = (arg('lang') && arg('lang') !== true ? arg('lang') : 'en,az,tr').split(',');
const only = arg('only');
const ipad = !!arg('ipad');
const size = ipad ? { width: 2064, height: 2752 } : { width: 1320, height: 2868 };
const dev = ipad ? 'ipad' : 'iphone';
const slides = JSON.parse(fs.readFileSync(path.join(here, 'slides.json'), 'utf8')).slides.filter(s => !only || s.id === only);
const mime = { '.html': 'text/html', '.json': 'application/json', '.png': 'image/png', '.js': 'text/javascript' };

const server = http.createServer((req, res) => {
  const p = path.join(repoRoot, decodeURIComponent(req.url.split('?')[0]));
  if (!p.startsWith(repoRoot) || !fs.existsSync(p) || fs.statSync(p).isDirectory()) { res.writeHead(404); return res.end(); }
  res.writeHead(200, { 'content-type': mime[path.extname(p)] || 'application/octet-stream' });
  fs.createReadStream(p).pipe(res);
});

(async () => {
  await new Promise(r => server.listen(0, '127.0.0.1', r));
  const port = server.address().port;
  const rel = '/' + path.relative(repoRoot, here).split(path.sep).join('/');
  const origin = `http://127.0.0.1:${port}${rel}`;
  const browser = await chromium.launch();
  const ctx = await browser.newContext({ viewport: size, deviceScaleFactor: 1 });
  const page = await ctx.newPage();
  let real = 0, ph = 0;
  for (const lang of langs) {
    const outDir = path.join(here, 'out', ipad ? 'ipad' : '', lang);
    fs.mkdirSync(outDir, { recursive: true });
    for (const s of slides) {
      const capDir = path.join(here, 'captures', ipad ? 'ipad' : '');
      const cands = [path.join(capDir, lang, s.id + '.png'), path.join(capDir, s.id + '.png')];
      const found = cands.find(f => fs.existsSync(f));
      const capUrl = found ? `${origin}/${path.relative(here, found).split(path.sep).join('/')}` : 'none';
      await page.goto(`${origin}/generate.html?id=${s.id}&lang=${lang}&device=${dev}&cap=${encodeURIComponent(capUrl)}`);
      await page.waitForSelector('body[data-ready="1"]', { timeout: 15000 });
      await page.evaluate(() => document.fonts.ready);
      const file = path.join(outDir, s.id + '.png');
      await page.screenshot({ path: file, clip: { x: 0, y: 0, ...size } });
      found ? real++ : ph++;
      console.log(`${found ? 'REAL       ' : 'PLACEHOLDER'}  ${path.relative(here, file)}`);
    }
  }
  if (!arg('no-sheet') && !ipad && !only) {
    const sp = await ctx.newPage();
    await sp.setViewportSize({ width: 3000, height: 1000 });
    await sp.goto(`${origin}/sheet.html`);
    await sp.waitForFunction(() => document.body.dataset.ready === '1', null, { timeout: 30000 });
    await sp.screenshot({ path: path.join(here, 'out', 'listing_contact_sheet.png'), fullPage: true });
    console.log('Contact sheet: out/listing_contact_sheet.png');
  }
  await browser.close(); server.close();
  console.log(`\nDone. Real captures used: ${real}. Placeholder panels: ${ph}.`);
  if (ph) console.log('Placeholders are NOT for upload. Drop real captures into captures/ and run again.');
})().catch(e => { console.error(e); try { server.close(); } catch (_) {} process.exit(1); });
