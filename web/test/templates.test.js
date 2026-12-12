// Mẫu sơ đồ mạng (sinh từ app máy tính – scripts/gen-web-templates.sh): đọc được, hợp lệ, 2 ngôn ngữ cùng bộ mẫu
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { normalize } from '../public/netmap.js';

const load = (lang) => JSON.parse(readFileSync(new URL(`../public/map-templates.${lang}.json`, import.meta.url), 'utf8'));

test('mẫu sơ đồ: 10 mẫu, đủ mức độ, dây nối đúng thiết bị', () => {
  const vi = load('vi'), en = load('en');
  assert.equal(vi.length, 10);
  assert.deepEqual(vi.map((t) => t.id), en.map((t) => t.id));
  for (const t of vi) {
    assert.ok([1, 2, 3].includes(t.level), t.id);
    assert.ok(t.name && t.desc, t.id);
    const d = normalize(t.map);
    assert.ok(d.nodes.length >= 3, t.id);
    assert.equal(d.links.length, t.map.links.length, t.id);
    const ids = new Set(d.nodes.map((n) => n.id));
    for (const l of d.links) assert.ok(ids.has(l.a) && ids.has(l.b), t.id);
    assert.ok(d.nodes.every((n) => !n.ip), `${t.id}: mẫu không chứa IP`);
  }
  assert.deepEqual([...new Set(vi.map((t) => t.level))].sort(), [1, 2, 3]);
});
