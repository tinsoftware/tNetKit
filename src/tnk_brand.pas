{ tNetKit – hằng số thương hiệu tinsoftware (theo TS-SKILL / docs/BRAND.md).
  Màu logo chỉ dùng cho logo & nhận diện; màu nút / chữ giao diện dùng bộ màu UI bên dưới. }
unit tnk_brand;

{$mode objfpc}{$H+}

interface

const
  AppName      = 'tNetKit';
  AppNameRest  = 'NetKit';                 // phần sau chữ "t" (màu xanh #3d9bff)
  AppVersion   = '0.1.0';
  { nguồn cập nhật, hỏi lần lượt – nguồn đầu tiên trả lời được thì dùng luôn (tnk_update):
    1. kho chỉ chứa bản phát hành (công khai) · 2. kho mã nguồn (có thể private → bỏ qua) · 3. tệp JSON trên tinsoftware.net }
  UpdateRepo   = 'tinsoftware/tNetKit-releases';
  UpdateRepo2  = 'tinsoftware/tNetKit';
  UpdateJsonUrl = 'https://www.tinsoftware.net/tNetKit-update.json';
  AppUrl       = 'https://tinsoftware.net/app/tnetkit';
  ReleasesUrl  = 'https://github.com/' + UpdateRepo + '/releases/latest';
  { hướng dẫn sử dụng – CI chép docs/*.md sang kho phát hành (công khai) khi phát hành }
  GuideUrlVi   = 'https://github.com/' + UpdateRepo + '/blob/main/docs/huong-dan-su-dung.md';
  GuideUrlEn   = 'https://github.com/' + UpdateRepo + '/blob/main/docs/user-guide.md';
  AppTagline   = 'Quét mạng & kiểm kê thiết bị';
  AppTaglineFull = 'tNetKit – Bộ công cụ quét, kiểm kê và giám sát mạng cho IT';
  Developer    = 'tinsoftware';
  DeveloperUrl = 'https://tinsoftware.net';
  DeveloperEmail = 'tinsoftware89@gmail.com';
  PrivacyNote  = 'tNetKit chạy hoàn toàn trên máy này. Danh sách thiết bị, lịch sử quét và ghi chú chỉ lưu trên máy, không gửi về tinsoftware.';
  ScopeNote    = 'Chỉ quét mạng bạn quản lý hoặc được chủ hệ thống cho phép bằng văn bản. Quét hệ thống của người khác khi chưa được phép có thể vi phạm pháp luật.';

  { Bộ màu nhận diện (hex) }
  HexTDark   = '#FDE047';  // chữ "t" / "tin" trên nền tối
  HexTLight  = '#F87171';  // chữ "t" / "tin" trên nền sáng
  HexBlue    = '#3d9bff';  // phần còn lại của tên app, chữ "software"
  HexLogoBlue = '#60A5FA';
  HexMy      = '#3E8C66';  // dữ liệu cá nhân (tên / ghi chú / nhóm người dùng tự đặt cho thiết bị)

  { Màu giao diện }
  HexNavy    = '#0F172A';  // thanh đầu
  HexNavy2   = '#1E293B';
  HexInk     = '#0F172A';
  HexText    = '#334155';
  HexMuted   = '#64748B';
  HexLine    = '#E2E8F0';
  HexSoft    = '#F1F5F9';
  HexPrimary = '#2563EB';  // nút hành động chính
  HexWarn    = '#D97706';
  HexDanger  = '#DC2626';
  HexOk      = '#15803D';  // thiết bị đang bật (online)
  HexLive    = '#E11D48';  // thiết bị mới / cảnh báo

  { Logo chính thức (SVG, assets/brand/tnk-logo.svg) }
  LogoSvg =
    '<svg width="44" height="44" xmlns="http://www.w3.org/2000/svg" viewBox="0 0 850.4 850.4"><defs><linearGradient' +
    ' id="tnk1" gradientUnits="userSpaceOnUse" x1="237.6595" y1="749.9621" x2="612.6929" y2="100.4062" gradientTran' +
    'sform="matrix(1 0 0 -1 0 850.39)"> <stop offset="0" stop-color="#FFFB59"/> <stop offset="0.05" stop-color="#EF' +
    'F16A"/> <stop offset="0.21" stop-color="#C6D697"/> <stop offset="0.38" stop-color="#A3C0BD"/> <stop offset="0.' +
    '54" stop-color="#88AFDA"/> <stop offset="0.69" stop-color="#75A3EE"/> <stop offset="0.85" stop-color="#6A9BFB"' +
    '/> <stop offset="1" stop-color="#6699FF"/> </linearGradient><linearGradient id="tnk2" gradientUnits="userSpace' +
    'OnUse" x1="377.3944" y1="506.4909" x2="536.4953" y2="230.9093" gradientTransform="matrix(1 0 0 -1 0 850.39)"> ' +
    '<stop offset="0" stop-color="#FFFB59"/> <stop offset="0.05" stop-color="#EFF16A"/> <stop offset="0.21" stop-co' +
    'lor="#C6D697"/> <stop offset="0.38" stop-color="#A3C0BD"/> <stop offset="0.54" stop-color="#88AFDA"/> <stop of' +
    'fset="0.69" stop-color="#75A3EE"/> <stop offset="0.85" stop-color="#6A9BFB"/> <stop offset="1" stop-color="#66' +
    '99FF"/> </linearGradient></defs><path fill="url(#tnk1)" d="M748.3,178.7L477.1,22.1c-32.2-18.5-71.7-18.5-103.9,' +
    '0L102.1,178.7c-32.1,18.6-51.9,52.9-51.9,90v313.1 c0,37.1,19.8,71.4,51.9,90l271.2,156.5c32.2,18.5,71.7,18.5,103' +
    '.9,0l271.2-156.5c32.1-18.6,51.9-52.9,51.9-90V268.6 C800.2,231.5,780.4,197.3,748.3,178.7z M734.2,581.8c0,13.5-7' +
    '.2,26-18.9,32.8L444.1,771.1c-11.7,6.7-26.1,6.7-37.9,0L208.4,656.9 h-0.9l0.1-0.4l-72.6-41.9c-11.7-6.8-18.9-19.3' +
    '-18.9-32.8V268.6c0-13.5,7.2-26,18.9-32.8L406.3,79.3c11.7-6.7,26.1-6.7,37.9,0 l195.8,113l0.2-0.1l-0.1,0.2l75.2,' +
    '43.4c11.7,6.8,18.9,19.3,18.9,32.8L734.2,581.8z"/><path fill="url(#tnk2)" d="M587.1,339.8l53-147.4l-0.2-0.1L483' +
    '.2,283c9.9,23.5,15,48.8,15,74.3c0,105.6-85.6,191.1-191.1,191.1 c-19.4,0-38.7-2.9-57.2-8.7l-42.1,116.8l0.7,0.4h' +
    '263.3l72-199.6H599l114.2-117.4H587.1z"/><circle fill="#FF6666" cx="307" cy="357.3" r="191.1"/><g fill="none" s' +
    'troke="#FFFFFF" stroke-width="20" stroke-linecap="round" stroke-linejoin="round"><rect x="262" y="236" width="' +
    '90" height="62" rx="12"/><path d="M307,298v52M207,350h200M207,350v44M307,350v44M407,350v44"/><rect x="179" y="' +
    '394" width="56" height="48" rx="10"/><rect x="279" y="394" width="56" height="48" rx="10"/><rect x="379" y="39' +
    '4" width="56" height="48" rx="10"/></g><g fill="#FFFFFF"><circle cx="285" cy="267" r="9"/><circle cx="329" cy=' +
    '"267" r="9"/></g></svg>';

  { Phông chữ hệ sinh thái: Chakra Petch (tiêu đề, số, nút) + Exo 2 (nội dung) }
  FontHead = 'Chakra Petch';
  FontBody = 'Exo 2';

implementation

end.
