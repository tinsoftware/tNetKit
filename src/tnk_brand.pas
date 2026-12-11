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
    'sform="matrix(1 0 0 -1 0 850.39)"><stop offset="0" stop-color="#FFFB59"/><stop offset="0.05" stop-color="#EFF1' +
    '6A"/><stop offset="0.21" stop-color="#C6D697"/><stop offset="0.38" stop-color="#A3C0BD"/><stop offset="0.54" s' +
    'top-color="#88AFDA"/><stop offset="0.69" stop-color="#75A3EE"/><stop offset="0.85" stop-color="#6A9BFB"/><stop' +
    ' offset="1" stop-color="#6699FF"/></linearGradient><linearGradient id="tnk2" gradientUnits="userSpaceOnUse" x1' +
    '="377.3944" y1="506.4909" x2="536.4953" y2="230.9093" gradientTransform="matrix(1 0 0 -1 0 850.39)"><stop offs' +
    'et="0" stop-color="#FFFB59"/><stop offset="0.05" stop-color="#EFF16A"/><stop offset="0.21" stop-color="#C6D697' +
    '"/><stop offset="0.38" stop-color="#A3C0BD"/><stop offset="0.54" stop-color="#88AFDA"/><stop offset="0.69" sto' +
    'p-color="#75A3EE"/><stop offset="0.85" stop-color="#6A9BFB"/><stop offset="1" stop-color="#6699FF"/></linearGr' +
    'adient></defs><path fill="url(#tnk1)" d="M748.3,178.7L477.1,22.1c-32.2-18.5-71.7-18.5-103.9,0L102.1,178.7c-32.' +
    '1,18.6-51.9,52.9-51.9,90v313.1 c0,37.1,19.8,71.4,51.9,90l271.2,156.5c32.2,18.5,71.7,18.5,103.9,0l271.2-156.5c3' +
    '2.1-18.6,51.9-52.9,51.9-90V268.6 C800.2,231.5,780.4,197.3,748.3,178.7z M734.2,581.8c0,13.5-7.2,26-18.9,32.8L44' +
    '4.1,771.1c-11.7,6.7-26.1,6.7-37.9,0L208.4,656.9 h-0.9l0.1-0.4l-72.6-41.9c-11.7-6.8-18.9-19.3-18.9-32.8V268.6c0' +
    '-13.5,7.2-26,18.9-32.8L406.3,79.3c11.7-6.7,26.1-6.7,37.9,0 l195.8,113l0.2-0.1l-0.1,0.2l75.2,43.4c11.7,6.8,18.9' +
    ',19.3,18.9,32.8L734.2,581.8z"/><path fill="url(#tnk2)" d="M587.1,339.8l53-147.4l-0.2-0.1L483.2,283c9.9,23.5,15' +
    ',48.8,15,74.3c0,105.6-85.6,191.1-191.1,191.1 c-19.4,0-38.7-2.9-57.2-8.7l-42.1,116.8l0.7,0.4h263.3l72-199.6H599' +
    'l114.2-117.4H587.1z"/><path fill="#FF6666" d="M362.1,321.6c-14.1-14.1-33.6-22.8-55.1-22.8v0h0v0c-21.5,0-41,8.7' +
    '-55.1,22.8c-14.1,14.1-22.8,33.6-22.8,55.1 h0v0h0c0,21.5,8.7,41,22.8,55.1c14.1,14.1,33.6,22.8,55.1,22.8v0h0h0v0' +
    'c21.5,0,41-8.7,55.1-22.8c2.2-2.2,4.3-4.6,6.2-7l0.1,0l0-0.1 c10.4-13.2,16.5-29.9,16.5-48h0v0v0h0C384.9,355.2,37' +
    '6.2,335.7,362.1,321.6z M333.9,311.1c8.8,3.6,16.6,8.9,23.2,15.5 c1.4,1.4,2.8,2.9,4.1,4.5c-6.8-0.3-13.4-0.2-19.7' +
    ',0.3c-1.3-4.8-4.9-8.8-9.5-10.5C332.7,317.6,333.3,314.4,333.9,311.1z M336.4,359.8c2.3,4.8,4.2,9.8,5.7,15.1c-1.9' +
    ',1.3-3.4,3.1-4.5,5.2c-7.1-0.9-13.9-2.2-20.5-3.9c2.7-8.1,5.3-16.6,7.8-25.4 c0.6,0.1,1.2,0.1,1.7,0.1c1.5,0,3-0.2' +
    ',4.4-0.6C333,353.3,334.8,356.5,336.4,359.8z M287.7,365.5c0.3-1.2,0.5-2.5,0.5-3.8 c0-2-0.4-3.9-1.2-5.6c1.4-0.9,' +
    '2.9-1.8,4.3-2.7c6.8-4,14.2-7.3,22.1-9.8c1.2,1.9,2.9,3.6,4.8,4.8c-2.5,9-5.1,17.6-7.9,25.9 C302.8,372,295.3,369.' +
    '1,287.7,365.5z M308.2,380.9c-2.8,8.2-5.8,16-8.7,23.6c-0.5-0.1-0.9-0.1-1.4-0.1c-4.9,0-9.1,2.8-11.2,6.9 c-11.7-4' +
    '.8-23.1-11.4-34.5-19.7c4.4-6.7,9.1-12.8,14.3-18.3c2.2,1.4,4.8,2.2,7.6,2.2c3.8,0,7.3-1.5,9.8-4 C292.2,375.4,300' +
    '.1,378.5,308.2,380.9z M307,305.8L307,305.8L307,305.8L307,305.8c7.1,0,13.9,1,20.3,3c-0.7,3.8-1.4,7.5-2.1,11.2 c' +
    '-3.3,0.3-6.4,1.7-8.7,3.8c-7.1-6-15.3-11.4-24.4-16.3C296.8,306.3,301.8,305.8,307,305.8z M256.9,326.6 c7.1-7.1,1' +
    '5.8-12.8,25.4-16.3c11.5,5.6,21.6,12,30.1,19.2c-0.8,1.8-1.2,3.9-1.2,6c0,0.6,0,1.1,0.1,1.7c-8.3,2.6-16.1,6.1-23.' +
    '3,10.4 c-1.7,1-3.4,2.1-5.1,3.2c-2.3-1.8-5.3-2.9-8.4-2.9c-4,0-7.6,1.7-10.1,4.4c-5.7-3.7-11.5-7.8-17.7-12.5 C249' +
    '.4,334.9,252.9,330.5,256.9,326.6z M236.1,379c0-0.7,0-1.5,0-2.2h0v0h0c0-11.1,2.5-21.5,7.1-30.9c6.1,4.6,12,8.7,1' +
    '7.7,12.4 c-0.3,1.1-0.4,2.2-0.4,3.4c0,2.4,0.6,4.6,1.6,6.5c-5.5,5.8-10.5,12.2-15.1,19.2c-3.5-2.8-7-5.7-10.5-8.8L' +
    '236.1,379z M237,388.3 c2.1,1.7,4.1,3.4,6.2,5.1c-1.2,2-2.3,4-3.4,6C238.5,395.8,237.6,392.1,237,388.3z M284.2,44' +
    '3.9c-10.4-3.5-19.8-9.4-27.4-17 c-5.5-5.5-10.2-12-13.7-19.1c1.8-3.5,3.6-6.9,5.6-10.2c12.1,8.9,24.3,15.8,36.9,20' +
    '.8c0.4,3.6,2.3,6.7,5,8.7 C288.5,432.7,286.4,438.2,284.2,443.9z M342.5,438.1c-10.4,6-22.6,9.5-35.5,9.5v0h0h0v0c' +
    '-5.5,0-10.9-0.6-16.1-1.8 c2-5.2,4.1-10.7,6.3-16.4c0.3,0,0.6,0,0.8,0c3.8,0,7.3-1.7,9.6-4.5c11.8,2.5,23.9,3.4,36' +
    '.6,2.7 C343.8,431.2,343.2,434.6,342.5,438.1z M345.2,420.7c-12,0.7-23.5,0-34.6-2.2c0.1-0.5,0.1-1,0.1-1.5c0-3.9-' +
    '1.8-7.5-4.7-9.8 c3-7.9,6-16,9-24.4c6.9,1.8,14,3.1,21.4,4.1c0.3,5.9,4.3,10.8,9.7,12.5C346.2,406.2,346,413.3,345' +
    '.2,420.7z M357.2,426.9 c-2.1,2.1-4.3,4-6.6,5.8c0.3-1.8,0.6-3.6,0.8-5.4c2-0.2,4-0.4,6.1-0.7L357.2,426.9z M364.4' +
    ',418.4c-4.1,0.7-8.1,1.3-12.1,1.7 c0.7-7.1,0.9-13.9,0.7-20.4c5.4-1.1,9.7-5.4,10.8-10.8c4.2,0.1,8.6,0.2,13.1,0.2' +
    'C374.9,400,370.6,409.9,364.4,418.4z M377.9,376.7 c0,1.9-0.1,3.8-0.2,5.6c-4.9,0-9.7-0.1-14.3-0.3c-1.8-5.7-7-9.8' +
    '-13.3-9.8c-0.5,0-1,0-1.5,0.1c-1.6-5.5-3.6-10.7-6-15.7 c-1.7-3.4-3.5-6.7-5.6-9.9c2.4-2.2,4.1-5.2,4.8-8.5c7.8-0.' +
    '6,16.1-0.6,24.8,0.1C373.8,349.4,377.9,362.6,377.9,376.7L377.9,376.7 L377.9,376.7L377.9,376.7L377.9,376.7z"/><p' +
    'ath fill="#FF6666" d="M307,166.2c-105.6,0-191.1,85.6-191.1,191.1S201.5,548.4,307,548.4s191.1-85.6,191.1-191.1 ' +
    'S412.6,166.2,307,166.2z M435.2,466.2H178.8c-4.6,0-8.3-3.7-8.3-8.3V294.1c0-4.6,3.7-8.3,8.3-8.3h70.5v-32.5c0-4.9' +
    ',4-9,9-9H353 c4.9,0,9,4,9,9v32.5h73.3c4.6,0,8.3,3.7,8.3,8.3v163.8C443.5,462.5,439.8,466.2,435.2,466.2z"/><path' +
    ' fill="#FF6666" d="M344,270c0-4.9-4-9-9-9h-58.7c-4.9,0-9,4-9,9v15.9H344V270z"/></svg>';

  { Phông chữ hệ sinh thái: Chakra Petch (tiêu đề, số, nút) + Exo 2 (nội dung) }
  FontHead = 'Chakra Petch';
  FontBody = 'Exo 2';

implementation

end.
