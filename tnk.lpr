{ tNetKit – quét mạng & kiểm kê thiết bị (tinsoftware). Bản giao diện.
  Có tham số --scan / --ports / --ping … thì chạy chế độ dòng lệnh (không mở cửa sổ). }
program tnk;

{$mode objfpc}{$H+}
{$R assets/tnk_assets.res}
{$R assets/tnk_data.res}    // cơ sở dữ liệu nhà sản xuất (OUI) – scripts/build-assets.sh
{$R assets/tnk_guide.res}   // Hướng dẫn sử dụng (scripts/build-guide.sh)

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Interfaces, Forms, Dialogs, SysUtils, tnk_sys,
  tnk_brand, tnk_cli, tnk_ui, tnk_i18n, tnk_model, tnk_update, tnk_kitlink, tnk_main;

{$R *.res}

function RelaunchLock: Boolean;
var
  i: Integer;
  again: Boolean;
begin
  again := False;
  for i := 1 to ParamCount do
    if (ParamStr(i) = '--relaunch') or (ParamStr(i) = '--moved-from') then   // --moved-from: bản cũ vừa Di chuyển… đang thoát
      again := True;
  // --relaunch: phiên cũ đang thoát (dừng quét, lưu dữ liệu) → chờ tối đa ~20 giây
  Result := AcquireInstanceLock;
  i := 0;
  while (not Result) and (i < 80) and again do
  begin
    Sleep(250);
    Inc(i);
    Result := AcquireInstanceLock;
  end;
end;

begin
  if IsCliMode then
  begin
    ExitCode := RunCli;
    Halt(ExitCode);
  end;
  Store.Load;
  I18nInit(Store.Settings.Lang);
  TranslateLclStrings;
  KitLinkInit;   // tKit Link: ghi danh tNetKit để app tinsoftware khác tìm thấy
  if not RelaunchLock then
  begin
    Application.Initialize;
    MessageDlg(AppName, _('tNetKit đang chạy.'), mtInformation, [mbOK], 0);
    Halt(0);
  end;
  CleanupUpdate;
  UiZoom := Store.Settings.Zoom;
  RequireDerivedFormResource := False;
  // giao diện dựng bằng code đã nhân DPI qua S() – tắt tự phóng của LCL
  Application.Scaled := False;
  Application.Title := AppName;
  Application.Initialize;
  RegisterBrandFonts;
  Application.CreateForm(TMainForm, MainForm);
  Application.Run;
end.
