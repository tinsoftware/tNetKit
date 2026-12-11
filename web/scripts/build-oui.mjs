// Sinh public/oui.json (bảng tra nhà sản xuất theo MAC) từ gói npm "oui-data" (IEEE OUI · BSD-2-Clause, silverwind).
// Cách chạy (trong thư mục web/):
//   npm i --no-save oui-data && node scripts/build-oui.mjs
//   hoặc: node scripts/build-oui.mjs đường/dẫn/oui-data/index.json
// Định dạng ra gọn: {"AABBCC":"Vendor", "AABBCCD":"…", "AABBCCDDE":"…"} – khoá 6 / 7 / 9 chữ số hex (MA-L / MA-M / MA-S),
// giá trị = dòng đầu tên tổ chức (bỏ địa chỉ). Trình duyệt tra tiền tố dài nhất trước (xem public/net.js › vendorOf).
import fs from 'node:fs';
import path from 'node:path';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
let src = process.argv[2];
if (!src) {
  try { src = createRequire(path.join(here, '..', 'package.json')).resolve('oui-data'); } catch {
    console.error('Chưa có gói oui-data. Chạy: npm i --no-save oui-data  (hoặc truyền đường dẫn tới index.json)');
    process.exit(1);
  }
}
const raw = JSON.parse(fs.readFileSync(src, 'utf8'));
const out = {};
for (const [k, v] of Object.entries(raw)) {
  const key = String(k).toUpperCase();
  if (!/^[0-9A-F]{6}([0-9A-F]|[0-9A-F]{3})?$/.test(key)) continue;
  const name = String(v || '').split('\n')[0].replace(/\s+/g, ' ').trim();
  if (name) out[key] = name.slice(0, 80);
}
const keys = Object.keys(out).sort();
const json = '{' + keys.map((k) => JSON.stringify(k) + ':' + JSON.stringify(out[k])).join(',\n') + '}\n';
const dst = path.join(here, '..', 'public', 'oui.json');
fs.writeFileSync(dst, json);
console.log(`oui.json: ${keys.length} mục, ${(json.length / 1024).toFixed(0)} KB → ${dst}`);
