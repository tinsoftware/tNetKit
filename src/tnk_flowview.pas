{ tNetKit – trang Giám sát › Lưu lượng (TFlowPanel): máy nhận NetFlow / IPFIX / sFlow (lõi tnk_flow) – biểu đồ 60 phút,
  máy gửi / nhận nhiều nhất, cặp trao đổi, ứng dụng, thiết bị gửi. Miễn phí: 1 thiết bị gửi, xem trực tiếp; Pro (pfFlow):
  nhiều thiết bị gửi + lưu tổng hợp từng giờ. Mở cổng tường lửa qua tnk_admin (hỏi lại, xin quyền từng lần). }
unit tnk_flowview;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, ExtCtrls, ComCtrls, Dialogs, Math, StrUtils,
  tnk_types, tnk_ui, tnk_field, tnk_admin, tnk_flow;

type
  TFlowPanel = class(TPanel)
  private
    FCol: TFlowCollector;
    FCfg: TFlowCfg;
    FSnap: TFlowSnapshot;
    FDemo: Boolean;
    FAdmin: TAdminJob;
    FTimer: TTimer;
    BtnOn: TTnkButton;
    LblInfo: TLabel;
    Pb: TPaintBox;
    LvSrc, LvDst, LvConv, LvApp: TListView;
    MInfo: TMemo;
    procedure OnClick_(Sender: TObject);
    procedure CfgClick(Sender: TObject);
    procedure FwClick(Sender: TObject);
    procedure ResetClick(Sender: TObject);
    procedure CopyClick(Sender: TObject);
    procedure ChartPaint(Sender: TObject);
    procedure TimerTick(Sender: TObject);
    procedure StartCollector;
    procedure StopCollector;
    procedure Fill;
    procedure UpdateBtn;
    procedure Say(const Msg: string);
  public
    OnStatus: TEmitProc;
    constructor CreatePanel(AOwner: TComponent; AParent: TWinControl; ADemo: Boolean);
    destructor Destroy; override;
  end;

implementation

uses
  Clipbrd, tnk_i18n, tnk_sys, tnk_net, tnk_model, tnk_pro, tnk_proform, tnk_panels, tnk_hostview, tnk_formkit, tnk_services;

type
  { giữ máy nhận lưu lượng khi dựng lại cửa sổ chính (đổi ngôn ngữ / cỡ chữ) – tnk_services }
  TFlowPark = class
    Col: TFlowCollector;
    Admin: TAdminJob;
    destructor Destroy; override;
  end;

const
  PARK_FLOW = 'flowview';  {noi18n}

destructor TFlowPark.Destroy;
begin
  if Col <> nil then
  begin
    Col.Terminate;
    Col.WaitFor;
    Col.Free;
  end;
  if Admin <> nil then
  begin
    Admin.WaitFor;
    Admin.Free;
  end;
  inherited Destroy;
end;

constructor TFlowPanel.CreatePanel(AOwner: TComponent; AParent: TWinControl; ADemo: Boolean);
var
  bar, rp, tp, grid, cell, main: TPanel;
  pk: TFlowPark;
  x, i: Integer;
  b: TTnkButton;
  lvs: array[0..3] of TListView;
  caps: array[0..3] of string;
  l: TLabel;
begin
  inherited Create(AOwner);
  Parent := AParent;
  Align := alClient;
  BevelOuter := bvNone;
  Color := ClrBg;
  FDemo := ADemo;
  FCfg := LoadFlowCfg;
  bar := TPanel.Create(Self);
  bar.Parent := Self;
  bar.Align := alTop;
  bar.Height := S(50);
  bar.BevelOuter := bvNone;
  bar.Color := ClrBg;
  BtnOn := MkBtn(Self, bar, _('Bật nhận'), 'power', bkPrimary, S(12), @OnClick_);
  BtnOn.Upper := True;
  BtnOn.FitWidth;
  x := BtnOn.Left + BtnOn.Width + S(6);
  b := MkBtn(Self, bar, _('Cài đặt…'), 'settings-2', bkLight, x, @CfgClick);
  x := b.Left + b.Width + S(6);
  b := MkBtn(Self, bar, _('Mở cổng tường lửa'), 'brick-wall', bkLight, x, @FwClick);
  b.Hint := _('Cho phép router / switch gửi NetFlow / IPFIX / sFlow vào máy này (chỉ mạng Domain / Riêng tư, cần quyền quản trị một lần).');
  b.ShowHint := True;
  x := b.Left + b.Width + S(6);
  b := MkBtn(Self, bar, '', 'rotate-ccw', bkLight, x, @ResetClick);
  b.IconOnly := True;
  b.Width := S(36);
  b.Hint := _('Xoá số liệu đang hiện, đếm lại từ đầu');
  b.ShowHint := True;
  x := b.Left + b.Width + S(6);
  b := MkBtn(Self, bar, '', 'copy', bkLight, x, @CopyClick);
  b.IconOnly := True;
  b.Width := S(36);
  b.Hint := _('Sao chép kết quả');
  b.ShowHint := True;
  LblInfo := TLabel.Create(Self);
  LblInfo.Parent := bar;
  LblInfo.Left := b.Left + b.Width + S(14);
  LblInfo.Top := S(17);
  LblInfo.Font.Color := ClrMuted;
  LblInfo.ShowAccelChar := False;
  rp := TPanel.Create(Self);
  rp.Parent := Self;
  rp.Align := alRight;
  rp.Width := S(320);
  rp.BevelOuter := bvNone;
  rp.Color := ClrBg;
  MInfo := TMemo.Create(Self);
  MInfo.Parent := rp;
  MInfo.Align := alClient;
  MInfo.ReadOnly := True;
  MInfo.WordWrap := True;
  MInfo.ScrollBars := ssAutoVertical;
  MInfo.Font.Name := UIFontBody;
  MInfo.Font.Size := FS(9);
  MInfo.BorderSpacing.Around := S(8);
  main := TPanel.Create(Self);
  main.Parent := Self;
  main.Align := alClient;
  main.BevelOuter := bvNone;
  main.Color := ClrBg;
  tp := TPanel.Create(Self);
  tp.Parent := main;
  tp.Align := alTop;
  tp.Height := S(150);
  tp.BevelOuter := bvNone;
  tp.Color := ClrBg;
  tp.BorderSpacing.Around := S(8);
  Pb := TPaintBox.Create(Self);
  Pb.Parent := tp;
  Pb.Align := alClient;
  Pb.OnPaint := @ChartPaint;
  grid := TPanel.Create(Self);
  grid.Parent := main;
  grid.Align := alClient;
  grid.BevelOuter := bvNone;
  grid.Color := ClrBg;
  grid.ChildSizing.ControlsPerLine := 2;
  grid.ChildSizing.Layout := cclLeftToRightThenTopToBottom;
  grid.ChildSizing.EnlargeHorizontal := crsHomogenousChildResize;
  grid.ChildSizing.EnlargeVertical := crsHomogenousChildResize;
  caps[0] := _('Máy gửi nhiều nhất');
  caps[1] := _('Máy nhận nhiều nhất');
  caps[2] := _('Cặp trao đổi');
  caps[3] := _('Ứng dụng (giao thức / cổng)');
  for i := 0 to 3 do
  begin
    cell := TPanel.Create(Self);
    cell.Parent := grid;
    cell.BevelOuter := bvNone;
    cell.Color := ClrBg;
    l := TLabel.Create(Self);
    l.Parent := cell;
    l.Align := alTop;
    l.Caption := caps[i];
    l.Font.Style := [fsBold];
    l.BorderSpacing.Left := S(10);
    l.BorderSpacing.Top := S(4);
    if i = 2 then
      lvs[i] := MkLv(Self, cell, [caps[i], _('Dữ liệu'), '%'], [200, 70, 44])  {noi18n}
    else
      lvs[i] := MkLv(Self, cell, [IfThen(i = 3, _('Ứng dụng'), _('Địa chỉ')), _('Dữ liệu'), '%'], [160, 70, 44]);  {noi18n}
  end;
  LvSrc := lvs[0];
  LvDst := lvs[1];
  LvConv := lvs[2];
  LvApp := lvs[3];
  FTimer := TTimer.Create(Self);
  FTimer.Interval := 2000;
  FTimer.OnTimer := @TimerTick;
  FTimer.Enabled := True;
  pk := TFlowPark(SvcTake(PARK_FLOW));
  if pk <> nil then
  begin
    FCol := pk.Col;   // máy nhận vẫn chạy từ cửa sổ trước – StartCollector bỏ qua
    FAdmin := pk.Admin;
    pk.Col := nil;
    pk.Admin := nil;
    pk.Free;
    if FCol <> nil then
      FSnap := FCol.Snapshot;
  end;
  if FDemo then
    FSnap := DemoFlow
  else if FCfg.On then
    StartCollector;
  UpdateBtn;
  Fill;
end;

destructor TFlowPanel.Destroy;
var
  pk: TFlowPark;
begin
  if SvcRebuilding then
  begin
    pk := TFlowPark.Create;
    pk.Col := FCol;
    pk.Admin := FAdmin;
    FCol := nil;
    FAdmin := nil;
    SvcPark(PARK_FLOW, pk);
  end;
  StopCollector;
  if FAdmin <> nil then
  begin
    FAdmin.WaitFor;
    FreeAndNil(FAdmin);
  end;
  inherited Destroy;
end;

procedure TFlowPanel.Say(const Msg: string);
begin
  if Assigned(OnStatus) then
    OnStatus(Msg);
end;

procedure TFlowPanel.StartCollector;
var
  pro: Boolean;
begin
  if FCol <> nil then
    Exit;
  pro := ProAllowed(pfFlow);
  FCol := TFlowCollector.Create(FCfg, pro, pro);
  FCol.Start;
  FSnap := FCol.Snapshot;
  AuditLog('flow-collector', 'on ' + FSnap.Listening);  {noi18n}
end;

procedure TFlowPanel.StopCollector;
begin
  if FCol = nil then
    Exit;
  FCol.Terminate;
  FCol.WaitFor;
  FreeAndNil(FCol);
  AuditLog('flow-collector', 'off');  {noi18n}
end;

procedure TFlowPanel.UpdateBtn;
begin
  if (FCol <> nil) or FDemo then
  begin
    BtnOn.Caption := _('Tắt nhận');
    BtnOn.Kind := bkLight;
  end
  else
  begin
    BtnOn.Caption := _('Bật nhận');
    BtnOn.Kind := bkPrimary;
  end;
  BtnOn.FitWidth;
end;

procedure TFlowPanel.OnClick_(Sender: TObject);
begin
  if FDemo then
  begin
    Say(_('Bản mẫu: số liệu minh hoạ.'));
    Exit;
  end;
  if FCol = nil then
  begin
    StartCollector;
    if FSnap.Listening = '' then
    begin
      Say(_('Không mở được cổng nhận: ') + FSnap.Errors);
      StopCollector;
    end
    else
    begin
      FCfg.On := True;
      SaveFlowCfg(FCfg);
      Say(_('Đang nhận lưu lượng: ') + FSnap.Listening);
    end;
  end
  else
  begin
    StopCollector;
    FCfg.On := False;
    SaveFlowCfg(FCfg);
  end;
  UpdateBtn;
  Fill;
end;

procedure TFlowPanel.CfgClick(Sender: TObject);
var
  f: TKitDlg;
  sNf, sSf: TTnkSpin;
  was: Boolean;
begin
  f := TKitDlg.Make(Self, _('Máy nhận lưu lượng'), 560);
  try
    sNf := f.Spin(_('Cổng NetFlow / IPFIX'), 1025, 65535, FCfg.NfPort);
    sSf := f.Spin(_('Cổng sFlow'), 1025, 65535, FCfg.SfPort);
    f.Lbl(_('Cổng UDP mặc định: NetFlow / IPFIX 2055 (IANA 4739 cho IPFIX cũng dùng được nếu đổi ở đây), sFlow 6343. Cổng trên 1024 không cần quyền quản trị.'), True);
    f.Lbl(_('Cấu hình trên thiết bị: Cisco "ip flow-export destination <IP máy này> 2055" · MikroTik IP › Traffic Flow (target, v9 / IPFIX) · pfSense / OPNsense softflowd / NetFlow · switch hỗ trợ sFlow: collector <IP máy này> 6343.'), True);
    if not f.Run(_('Lưu'), 'save') then
      Exit;
    FCfg.NfPort := sNf.Value;
    FCfg.SfPort := sSf.Value;
    if not FDemo then
      SaveFlowCfg(FCfg);
    was := FCol <> nil;
    if was then
    begin
      StopCollector;
      StartCollector;
    end;
    Fill;
  finally
    f.Free;
  end;
end;

procedure TFlowPanel.FwClick(Sender: TObject);
var
  a: TAdminAction;
begin
  if FAdmin <> nil then
    Exit;
  a := ActFlowPorts(FCfg.NfPort, FCfg.SfPort);
  if not a.Supported then
  begin
    MessageDlg(a.Title + LineEnding + a.Note, mtInformation, [mbOK], 0);
    Exit;
  end;
  if not ConfirmAction(Self, a) then
    Exit;
  if FDemo then
  begin
    Say(_('Bản mẫu: không thực hiện thao tác.'));
    Exit;
  end;
  FAdmin := TAdminJob.Create(a);
  Say(Format(_('Đang thực hiện: %s…'), [a.Title]));
end;

procedure TFlowPanel.ResetClick(Sender: TObject);
begin
  if FCol <> nil then
    FCol.Reset;
  TimerTick(nil);
end;

procedure TFlowPanel.CopyClick(Sender: TObject);
begin
  Clipboard.AsText := FlowText(FSnap, FLOW_TOP);
  Say(_('Đã sao chép kết quả.'));
end;

procedure FillTops(Lv: TListView; const T: TFlowTops; Total: Int64);
var
  i: Integer;
  it: TListItem;
begin
  Lv.Items.BeginUpdate;
  try
    Lv.Items.Clear;
    for i := 0 to High(T) do
    begin
      it := Lv.Items.Add;
      it.Caption := T[i].Key;
      it.SubItems.Add(FlowBytesText(T[i].Bytes));
      if Total > 0 then
        it.SubItems.Add(FormatFloat('0.0', 100 * T[i].Bytes / Total))
      else
        it.SubItems.Add('');
    end;
  finally
    Lv.Items.EndUpdate;
  end;
end;

procedure TFlowPanel.Fill;
var
  sl: TStringList;
  i: Integer;
begin
  FillTops(LvSrc, FSnap.Src, FSnap.TotalBytes);
  FillTops(LvDst, FSnap.Dst, FSnap.TotalBytes);
  FillTops(LvConv, FSnap.Conv, FSnap.TotalBytes);
  FillTops(LvApp, FSnap.Apps, FSnap.TotalBytes);
  Pb.Invalidate;
  if (FCol = nil) and not FDemo then
    LblInfo.Caption := _('Đang tắt – bấm BẬT NHẬN.')
  else
    LblInfo.Caption := Format(_('%s từ %s · %d thiết bị gửi'), [FlowBytesText(FSnap.TotalBytes),
      FormatDateTime('hh:nn', FSnap.Since), Length(FSnap.Exporters)]) + IfThen(not ProAllowed(pfFlow), ' · ' + _('miễn phí 1 thiết bị gửi'), '');  {noi18n}
  sl := TStringList.Create;
  try
    if FSnap.Listening <> '' then
      sl.Add(_('Đang nghe: ') + FSnap.Listening);
    if FSnap.Errors <> '' then
      sl.Add(_('Lỗi: ') + FSnap.Errors);
    sl.Add('');
    sl.Add(_('Thiết bị gửi:'));
    if Length(FSnap.Exporters) = 0 then
      sl.Add('  ' + _('(chưa có)'));
    for i := 0 to High(FSnap.Exporters) do
      sl.Add(Format('  %s · %s · %d gói · %s%s', [IpToStr(FSnap.Exporters[i].Ip), FSnap.Exporters[i].Kind,  {noi18n}
        FSnap.Exporters[i].Packets, FormatDateTime('hh:nn:ss', FSnap.Exporters[i].Last),
        IfThen(FSnap.Exporters[i].Accepted, '', ' · ' + _('bỏ qua – Pro'))]));  {noi18n}
    if FSnap.Dropped > 0 then
      sl.Add(Format(_('%d gói từ thiết bị gửi thứ hai trở đi bị bỏ qua – nhận nhiều thiết bị gửi là tính năng Pro.'), [FSnap.Dropped]));
    if FSnap.NoTemplate > 0 then
      sl.Add(Format(_('%d nhóm dữ liệu chờ template (NetFlow v9 / IPFIX gửi template định kỳ – đợi vài phút).'), [FSnap.NoTemplate]));
    sl.Add('');
    sl.Add(_('Router / switch / tường lửa tự gửi thống kê lưu lượng (NetFlow v5 / v9, IPFIX, sFlow) về máy này – tNetKit không bắt gói, không cần Npcap.'));
    sl.Add('');
    sl.Add(_('Cách bật trên thiết bị: xem nút Cài đặt…; mở cổng tường lửa nếu máy này bật tường lửa.'));
    sl.Add(_('sFlow là lấy mẫu (1 trên N gói) nên số liệu là ước tính; NetFlow / IPFIX đếm đủ trừ khi thiết bị bật lấy mẫu.'));
    if ProAllowed(pfFlow) then
      sl.Add(_('Pro: tổng hợp từng giờ được lưu ở thư mục flows.'));
    MInfo.Text := sl.Text;
  finally
    sl.Free;
  end;
end;

procedure TFlowPanel.ChartPaint(Sender: TObject);
var
  c: TCanvas;
  i, w, h, x0, bw, bh: Integer;
  mx: Int64;
  r: TRect;
begin
  c := Pb.Canvas;
  c.Brush.Color := ClrBg;
  c.FillRect(Pb.ClientRect);
  c.Font.Name := UIFontBody;
  c.Font.Size := FS(8);
  w := Pb.ClientWidth;
  h := Pb.ClientHeight - S(18);
  mx := 1;
  for i := 0 to 59 do
    mx := Max(mx, FSnap.Minutes[i]);
  x0 := S(70);
  bw := Max(2, (w - x0) div 60);
  c.Font.Color := ClrMuted;
  c.Brush.Style := bsClear;
  c.TextOut(0, 0, FlowBytesText(mx) + _('/phút'));
  c.TextOut(0, h - c.TextHeight('0'), '0');
  c.TextOut(x0, h + S(2), _('60 phút trước'));
  c.TextOut(w - c.TextWidth(_('bây giờ')) - S(2), h + S(2), _('bây giờ'));
  c.Brush.Style := bsSolid;
  c.Pen.Color := ClrLine;
  c.Line(x0, h, w, h);
  c.Brush.Color := ClrPrimary;
  c.Pen.Color := ClrPrimary;
  for i := 0 to 59 do
  begin
    bh := Round((h - S(4)) * FSnap.Minutes[i] / mx);
    if bh <= 0 then
      Continue;
    r := Rect(x0 + i * bw + 1, h - bh, x0 + (i + 1) * bw - 1, h);
    c.FillRect(r);
  end;
end;

procedure TFlowPanel.TimerTick(Sender: TObject);
var
  ok: Boolean;
  outp: string;
begin
  if (FAdmin <> nil) and FAdmin.Finished then
  begin
    FAdmin.WaitFor;
    ok := FAdmin.Ok;
    outp := Trim(FAdmin.Output);
    FreeAndNil(FAdmin);
    if ok then
      Say(_('Đã mở cổng tường lửa cho máy nhận lưu lượng.'))
    else
      Say(_('Không mở được cổng tường lửa: ') + Copy(outp, 1, 200));
  end;
  if FCol = nil then
    Exit;
  if not IsVisible and (Sender <> nil) then
    Exit;
  FSnap := FCol.Snapshot;
  Fill;
end;

end.
