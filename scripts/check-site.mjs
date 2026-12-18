import fs from 'node:fs';
import path from 'node:path';
import vm from 'node:vm';

const root = process.cwd();
const htmlFiles = fs.readdirSync(root).filter(p => p.endsWith('.html') && !p.startsWith('scratch'));
const errors = [];
const warnings = [];
const external = new Set();

const forbiddenPatterns = [
  { re: /wallets-hub|wallets-dashboard|wallets-directory|wallet\.html|pay\.html|اجمع محافظك/i, label: 'removed wallets reference' },
  { re: /supabase\.min\.js|supabase-client\.js|supabase\.co|sb_publishable_|sb_secret_|gsk_/i, label: 'database or secret key reference' },
  { re: /ADMIN_PIN/i, label: 'legacy client PIN' },
  { re: /cart\.html|checkout\.html|login\.html|account\.html|admin\.html/i, label: 'removed commerce/account page link' },
  { re: /floating-btn\s+tg/i, label: 'removed floating Telegram button' },
  { re: /https?:\/\/t\.me\/|AljahfaliDigitalBot|Mohammed_Ali_Aljahfali|btn-telegram|social-btn\s+telegram/i, label: 'removed Telegram contact link or button' }
];

for (const file of htmlFiles) {
  const html = fs.readFileSync(file, 'utf8');

  for (const match of html.matchAll(/\b(?:href|src)\s*=\s*["']([^"']+)["']/g)) {
    const ref = match[1].replace(/&amp;/g, '&');
    if (/^(?:https?:)?\/\//.test(ref)) { external.add(ref); continue; }
    if (/^(?:mailto:|tel:|data:|#)/.test(ref)) continue;
    const local = decodeURIComponent(ref.split(/[?#]/)[0]);
    if (local && !fs.existsSync(path.resolve(root, local))) {
      errors.push(`${file}: missing local asset or link ${local}`);
    }
  }

  for (const match of html.matchAll(/<a\b[^>]*\btarget\s*=\s*["']_blank["'][^>]*>/gi)) {
    const tag = match[0];
    if (!/\brel\s*=\s*["'][^"']*noopener[^"']*noreferrer[^"']*["']/i.test(tag) &&
        !/\brel\s*=\s*["'][^"']*noreferrer[^"']*noopener[^"']*["']/i.test(tag)) {
      errors.push(`${file}: target="_blank" missing rel="noopener noreferrer": ${tag.slice(0, 120)}`);
    }
  }

  for (const match of html.matchAll(/<script\b([^>]*)>([\s\S]*?)<\/script>/gi)) {
    if (/src=|application\/ld\+json|application\/json/.test(match[1])) continue;
    try { new vm.Script(match[2], { filename: file }); }
    catch (e) { errors.push(`${file}: script syntax error: ${e.message}`); }
  }

  for (const { re, label } of forbiddenPatterns) {
    if (re.test(html)) errors.push(`${file}: contains ${label}`);
  }
}

for (const file of ['script.js', ...fs.readdirSync('assets/js').filter(p => p.endsWith('.js')).map(p => 'assets/js/' + p)]) {
  const code = fs.readFileSync(file, 'utf8');
  try { new vm.Script(code, { filename: file }); }
  catch (e) { errors.push(`${file}: JS syntax error: ${e.message}`); }

  if (!file.endsWith('assistant.js') && /sb_publishable_|sb_secret_|supabase\.co/i.test(code)) {
    errors.push(`${file}: contains forbidden Supabase credential or URL`);
  }
}

const products = JSON.parse(fs.readFileSync('assets/data/products.json', 'utf8'));
for (const p of products) {
  if (!fs.existsSync(p.icon)) errors.push(`${p.id}: missing icon ${p.icon}`);
  if ('prices' in p || 'previous_prices' in p || 'compare_at_prices' in p) {
    errors.push(`${p.id}: catalog still contains price field`);
  }
  if (/مضمون|ضمان كامل/.test(JSON.stringify(p))) {
    errors.push(`${p.id}: catalog still contains forbidden guarantee label`);
  }
}

const sitemap = fs.readFileSync('sitemap.xml', 'utf8');
if (!sitemap.includes('xmlns="http://www.sitemaps.org/schemas/sitemap/0.9"')) {
  errors.push('sitemap.xml: invalid namespace');
}
if (/wallets|pay\.html|cart\.html|checkout\.html|login\.html|account\.html|admin\.html/.test(sitemap)) {
  errors.push('sitemap.xml: contains removed page URLs');
}

fs.mkdirSync('test-results', { recursive: true });
fs.writeFileSync('test-results/static-check.json', JSON.stringify({
  date: new Date().toISOString(),
  pages: htmlFiles.length,
  products: products.length,
  errors,
  warnings,
  externalLinks: [...external]
}, null, 2));

console.log(JSON.stringify({ pages: htmlFiles.length, products: products.length, externalLinks: external.size, errors, warnings }, null, 2));
process.exitCode = errors.length ? 1 : 0;
