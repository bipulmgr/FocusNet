// Renders icon.svg and feature.html with the preinstalled Chromium.
//   node store/source/render.js
const { chromium } = require('playwright');
const path = require('path');
(async () => {
  const dir = __dirname;
  const b = await chromium.launch();
  const p = await b.newPage({ viewport: { width: 1024, height: 1024 } });
  await p.goto('file://' + path.join(dir, 'icon.svg'));
  await p.screenshot({ path: path.join(dir, 'icon_1024.png'), clip: { x: 0, y: 0, width: 1024, height: 1024 } });
  await p.setViewportSize({ width: 1024, height: 500 });
  await p.goto('file://' + path.join(dir, 'feature.html'));
  await p.evaluate(() => document.fonts.ready);
  await p.waitForTimeout(300);
  await p.screenshot({ path: path.join(dir, 'feature_raw.png'), clip: { x: 0, y: 0, width: 1024, height: 500 } });
  await b.close();
})();
