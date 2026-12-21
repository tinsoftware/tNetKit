// Trang blog (không nạp app.js): nút sáng / tối – giống phần đầu app.js (cookie ts_theme dùng chung *.tinsoftware.net).
import { ic } from './icons.js';

const th = document.getElementById('th');
const setTh = () => { th.innerHTML = ic(document.documentElement.dataset.theme === 'dark' ? 'moon' : 'sun'); };
if (th) {
  setTh();
  th.onclick = () => {
    const d = document.documentElement, n = d.dataset.theme === 'dark' ? 'light' : 'dark';
    d.dataset.theme = n;
    const dom = location.hostname.endsWith('tinsoftware.net') ? '; domain=.tinsoftware.net' : '';
    document.cookie = `ts_theme=${n}; path=/; max-age=31536000; SameSite=Lax${location.protocol === 'https:' ? '; Secure' : ''}${dom}`;
    setTh();
  };
}
