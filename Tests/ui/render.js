// Turns the UI test's SVGs (Tests/ui/out/*.svg) into PNGs beside them, using the Playwright
// Chromium that comes with the dev environment. Run after lua5.1 Tests/ui/run.lua:
//   node Tests/ui/render.js [name ...]   (EYE_THEME=slate: the screens in Tests/ui/out/slate;
//   EYE_UI_DATA=showcase: Tests/ui/out/showcase, drawn at twice the size for the store page)
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');
(async () => {
  const theme = process.env.EYE_THEME;
  const showcase = process.env.EYE_UI_DATA === 'showcase';
  const dir = path.join(__dirname, 'out', showcase ? 'showcase' : '', theme && theme !== 'lantern' ? theme : '');
  const want = process.argv.slice(2);
  const files = fs.readdirSync(dir).filter(f => f.endsWith('.svg') && (!want.length || want.includes(f.slice(0, -4))));
  const browser = await chromium.launch();
  const page = await browser.newPage({ deviceScaleFactor: showcase ? 2 : 1 });
  for (const f of files) {
    const svg = fs.readFileSync(path.join(dir, f), 'utf8');
    const m = svg.match(/width="(\d+)" height="(\d+)"/);
    await page.setViewportSize({ width: +m[1], height: +m[2] });
    // Loaded from a file beside the SVG, so the art it links (file:// PNGs) can load.
    const html = path.join(dir, f.replace(/\.svg$/, '.html'));
    fs.writeFileSync(html, `<html><body style="margin:0;background:#2b2f36">${svg}</body></html>`);
    await page.goto('file://' + html);
    await page.waitForLoadState('load');
    await page.screenshot({ path: path.join(dir, f.replace(/\.svg$/, '.png')) });
    fs.unlinkSync(html);
  }
  await browser.close();
  console.log(`rendered ${files.length} screens to ${dir}`);
})();
