{ tNetKit – bản dòng lệnh (không cần thư viện giao diện) – chạy trên máy chủ, Task Scheduler, cron. }
program tnkcli;

{$mode objfpc}{$H+}
{$R assets/tnk_data.res}   // cơ sở dữ liệu nhà sản xuất (OUI) – scripts/build-assets.sh

uses
  {$IFDEF UNIX}cthreads, cwstring,{$ENDIF}
  {$IFDEF WINDOWS}Windows,{$ENDIF}
  SysUtils, tnk_cli, tkit_browser, tnk_nativehost;

begin
  // mọi chuỗi trong chương trình là UTF-8 (tên máy, đường dẫn tiếng Việt)
  SetMultiByteConversionCodePage(CP_UTF8);
  SetMultiByteRTLFileSystemCodePage(CP_UTF8);
  {$IFDEF WINDOWS}
  SetConsoleOutputCP(CP_UTF8);
  {$ENDIF}
  // trình duyệt gọi (extension tKit tinsoftware – Native Messaging): tham số chrome-extension://… / tkit@tinsoftware.net
  if KitIsNativeHostLaunch then
    NativeHostRun
  else
    ExitCode := RunCli;
end.
