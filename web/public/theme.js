// Sáng / tối: cookie ts_theme (dùng chung các trang *.tinsoftware.net), không có thì theo máy – chạy trước khi vẽ trang để không nháy màu
try { const c = /(?:^|;\s*)ts_theme=(light|dark)/.exec(document.cookie); document.documentElement.dataset.theme = c ? c[1] : (matchMedia('(prefers-color-scheme: dark)').matches ? 'dark' : 'light'); } catch (e) { /* bị chặn */ }
