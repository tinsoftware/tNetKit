{ tNetKit – Công cụ › Đo tốc độ LAN (TBwPanel): đo tốc độ thật giữa 2 máy chạy tNetKit (lõi tnk_bw, TCP 8771).
  Máy này có thể BẬT MÁY CHỦ ĐO (máy khác đo tới) và / hoặc ĐO tới máy chủ khác: tải lên, tải xuống hoặc cả hai,
  biểu đồ Mb/s từng giây, lịch sử các lần đo trong phiên. Mở cổng tường lửa qua tnk_admin. }
unit tnk_bwview;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, ExtCtrls, ComCtrls, Dialogs, Math, StrUtils,
  tnk_types, tnk_ui, tnk_field, tnk_combo, tnk_admin, tnk_bw;

type
  TBwPanel = class(TPanel)
  private
    FSrv: TBwServer;
    FCl: TBwClient;
    FQueue: array of TBwMode;
    FHist: TBwResults;
    FLive: array of Double;
    FLiveMode: TBwMode;
    FDemo: Boolean;
    FAdmin: TAdminJob;
    FTimer: TTimer;
    BtnSrv, BtnRun: TTnkButton;
    LblSrv, LblRes: TLabel;
    EPeer: TEdit;
    SSecs: TTnkSpin;
    CMode: TTnkCombo;
    Pb: TPaintBox;
    Lv: TListView;
    procedure SrvClick(Sender: TObject);
    procedure FwClick(Sender: TObject);
    procedure RunClick(Sender: TObject);
    procedure CopyClick(Sender: TObject);
    procedure ChartPaint(Sender: TObject);
    procedure TimerTick(Sender: TObject);
    procedure NextInQueue;
    procedure FillHist;
    procedure UpdateSrv;
    procedure Say(const Msg: string);
  public
    OnStatus: TEmitProc;
    constructor CreatePanel(AOwner: TComponent; AParent: TWinControl; ADemo: Boolean);
    destructor Destroy; override;
  end;

implementation

uses
  Clipbrd, tnk_i18n, tnk_sys, tnk_net, tnk_model, tnk_panels, tnk_hostview, tnk_services;

type
  { giữ máy chủ đo / lần đo đang chạy + kết quả khi dựng lại cửa sổ chính (đổi ngôn ngữ / cỡ chữ) – tnk_services }
  TBwPark = class
    Srv: TBwServer;
    Cl: TBwClient;
    Admin: TAdminJob;
    Queue: array of TBwMode;
    Hist: TBwResults;
    Live: array of Double;
    LiveMode: TBwMode;
    Res: string;
    destructor Destroy; override;
  end;

const
  PARK_BW = 'bwview';  {noi18n}

destructor TBwPark.Destroy;
begin
  if Cl <> nil then
  begin
    Cl.Terminate;
    Cl.WaitFor;
    Cl.Free;
  end;
  if Srv <> nil then
  begin
    Srv.Terminate;
    Srv.WaitFor;
    Srv.Free;
  end;
  if Admin <> nil then
  begin
    Admin.WaitFor;
    Admin.Free;
  end;
  inherited Destroy;
end;

constructor TBwPanel.CreatePanel(AOwner: TComponent; AParent: TWinControl; ADemo: Boolean);
var
  bar, bar2: TPanel;
  pk: TBwPark;
  x: Integer;
  b: TTnkButton;
  l: TLabel;
begin
  inherited Create(AOwner);
  Parent := AParent;
  Align := alClient;
  BevelOuter := bvNone;
  Color := ClrBg;
  FDemo := ADemo;
  // hàng 1: máy chủ đo
  bar := TPanel.Create(Self);
  bar.Parent := Self;
  bar.Align := alTop;
  bar.Height := S(50);
  bar.BevelOuter := bvNone;
  bar.Color := ClrBg;
  BtnSrv := MkBtn(Self, bar, _('Bật máy chủ đo'), 'server', bkLight, S(12), @SrvClick);
  BtnSrv.Upper := True;
  BtnSrv.FitWidth;
  BtnSrv.Hint := Format(_('Cho máy khác đo băng thông tới máy này (TCP %d, chỉ máy trong phạm vi cho phép).'), [BW_PORT]);
  BtnSrv.ShowHint := True;
  x := BtnSrv.Left + BtnSrv.Width + S(6);
  b := MkBtn(Self, bar, _('Mở cổng tường lửa'), 'brick-wall', bkLight, x, @FwClick);
  x := b.Left + b.Width + S(14);
  LblSrv := TLabel.Create(Self);
  LblSrv.Parent := bar;
  LblSrv.Left := x;
  LblSrv.Top := S(17);
  LblSrv.Font.Color := ClrMuted;
  LblSrv.ShowAccelChar := False;
  // hàng 2: đo
  bar2 := TPanel.Create(Self);
  bar2.Parent := Self;
  bar2.Align := alTop;
  bar2.Top := bar.Top + bar.Height + 1;
  bar2.Height := S(50);
  bar2.BevelOuter := bvNone;
  bar2.Color := ClrBg;
  l := TLabel.Create(Self);
  l.Parent := bar2;
  l.Caption := _('Máy chủ đo');
  l.SetBounds(S(14), S(17), S(90), S(22));
  l.AutoSize := True;
  EPeer := TEdit.Create(Self);
  EPeer.Parent := bar2;
  EPeer.SetBounds(l.Left + l.Width + S(8), S(11), S(170), S(28));
  EPeer.TextHint := '192.168.1.10';  {noi18n}
  EPeer.Text := LoadBwPeer;
  x := EPeer.Left + EPeer.Width + S(8);
  CMode := TTnkCombo.Create(Self);
  CMode.Parent := bar2;
  CMode.Items.Add(_('Cả hai chiều'));
  CMode.Items.Add(_('Tải lên'));
  CMode.Items.Add(_('Tải xuống'));
  CMode.ItemIndex := 0;
  CMode.SetBounds(x, S(10), S(150), S(30));
  x := CMode.Left + CMode.Width + S(8);
  SSecs := TTnkSpin.Create(Self);
  SSecs.Parent := bar2;
  SSecs.MinValue := 1;
  SSecs.MaxValue := BW_MAX_SEC;
  SSecs.Value := 10;
  SSecs.SetBounds(x, S(10), S(90), S(30));
  SSecs.Hint := _('Số giây mỗi chiều');
  SSecs.ShowHint := True;
  x := SSecs.Left + SSecs.Width + S(8);
  BtnRun := MkBtn(Self, bar2, _('Đo'), 'gauge', bkPrimary, x, @RunClick);
  BtnRun.Upper := True;
  BtnRun.FitWidth;
  x := BtnRun.Left + BtnRun.Width + S(6);
  b := MkBtn(Self, bar2, '', 'copy', bkLight, x, @CopyClick);
  b.IconOnly := True;
  b.Width := S(36);
  b.Hint := _('Sao chép kết quả');
  b.ShowHint := True;
  LblRes := TLabel.Create(Self);
  LblRes.Parent := Self;
  LblRes.Align := alTop;
  LblRes.Top := bar2.Top + bar2.Height + 1;
  LblRes.BorderSpacing.Left := S(14);
  LblRes.BorderSpacing.Top := S(4);
  LblRes.Font.Name := UIFontHead;
  LblRes.Font.Size := FS(18);
  LblRes.Font.Style := [fsBold];
  LblRes.Font.Color := ClrPrimary;
  LblRes.ShowAccelChar := False;
  LblRes.Caption := ' ';
  Lv := MkLv(Self, Self, [_('Lúc'), _('Máy chủ đo'), _('Chiều'), 'Mb/s', _('Giây'), _('Dữ liệu')], [80, 150, 260, 90, 60, 100]);  {noi18n}
  Lv.Parent.Align := alBottom;
  Lv.Parent.Height := S(210);
  Pb := TPaintBox.Create(Self);
  Pb.Parent := Self;
  Pb.Align := alClient;
  Pb.BorderSpacing.Around := S(12);
  Pb.OnPaint := @ChartPaint;
  FTimer := TTimer.Create(Self);
  FTimer.Interval := 250;
  FTimer.OnTimer := @TimerTick;
  FTimer.Enabled := True;
  if FDemo then
  begin
    FHist := DemoBw;
    FLive := Copy(FHist[1].PerSec);
    FLiveMode := bmDown;
    LblRes.Caption := Format('↑ %.0f Mb/s   ↓ %.0f Mb/s', [FHist[0].Mbps, FHist[1].Mbps]);  {noi18n}
    EPeer.Text := '192.168.1.10';  {noi18n}
  end;
  pk := TBwPark(SvcTake(PARK_BW));
  if pk <> nil then
  begin
    FSrv := pk.Srv;   // máy chủ đo / lần đo vẫn chạy từ cửa sổ trước
    FCl := pk.Cl;
    FAdmin := pk.Admin;
    FQueue := pk.Queue;
    FHist := pk.Hist;
    FLive := pk.Live;
    FLiveMode := pk.LiveMode;
    LblRes.Caption := pk.Res;
    BtnRun.Enabled := FCl = nil;
    pk.Srv := nil;
    pk.Cl := nil;
    pk.Admin := nil;
    pk.Free;
  end;
  UpdateSrv;
  FillHist;
end;

destructor TBwPanel.Destroy;
var
  pk: TBwPark;
begin
  if SvcRebuilding then
  begin
    pk := TBwPark.Create;
    pk.Srv := FSrv;
    pk.Cl := FCl;
    pk.Admin := FAdmin;
    pk.Queue := FQueue;
    pk.Hist := FHist;
    pk.Live := FLive;
    pk.LiveMode := FLiveMode;
    pk.Res := LblRes.Caption;
    FSrv := nil;
    FCl := nil;
    FAdmin := nil;
    SvcPark(PARK_BW, pk);
  end;
  if FCl <> nil then
  begin
    FCl.Terminate;
    FCl.WaitFor;
    FreeAndNil(FCl);
  end;
  if FSrv <> nil then
  begin
    FSrv.Terminate;
    FSrv.WaitFor;
    FreeAndNil(FSrv);
  end;
  if FAdmin <> nil then
  begin
    FAdmin.WaitFor;
    FreeAndNil(FAdmin);
  end;
  inherited Destroy;
end;

procedure TBwPanel.Say(const Msg: string);
begin
  if Assigned(OnStatus) then
    OnStatus(Msg);
end;

procedure TBwPanel.UpdateSrv;
var
  ips: string;
  ifs: TNetIfaceArray;
  i: Integer;
begin
  if FSrv = nil then
  begin
    BtnSrv.Caption := _('Bật máy chủ đo');
    LblSrv.Caption := _('Máy chủ đo đang tắt.');
  end
  else
  begin
    BtnSrv.Caption := _('Tắt máy chủ đo');
    ips := '';
    ifs := ListIfaces;
    for i := 0 to High(ifs) do
      if (ifs[i].Ip <> 0) and IsPrivateIp(ifs[i].Ip) then
        ips := ips + IfThen(ips <> '', ', ', '') + IpToStr(ifs[i].Ip);
    LblSrv.Caption := Format(_('Đang nghe TCP %d – máy khác nhập %s · %d lần đo'), [FSrv.Port, ips, FSrv.Sessions]) +
      IfThen(FSrv.Last <> '', ' · ' + FSrv.Last, '');
  end;
  BtnSrv.FitWidth;
end;

procedure TBwPanel.SrvClick(Sender: TObject);
begin
  if FDemo then
  begin
    Say(_('Bản mẫu: không mở cổng thật.'));
    Exit;
  end;
  if FSrv = nil then
  begin
    FSrv := TBwServer.Create(BW_PORT);
    if FSrv.Err <> '' then
    begin
      Say(_('Không mở được cổng: ') + FSrv.Err);
      FreeAndNil(FSrv);
    end
    else
    begin
      FSrv.Start;
      AuditLog('bw-server', 'on');  {noi18n}
    end;
  end
  else
  begin
    FSrv.Terminate;
    FSrv.WaitFor;
    FreeAndNil(FSrv);
    AuditLog('bw-server', 'off');  {noi18n}
  end;
  UpdateSrv;
end;

procedure TBwPanel.FwClick(Sender: TObject);
var
  a: TAdminAction;
begin
  if FAdmin <> nil then
    Exit;
  a := ActFwPorts('fw_bw', 'tNetKit bandwidth test', Format(_('Mở cổng tường lửa cho máy chủ đo băng thông (TCP %d)'), [BW_PORT]),  {noi18n}
    'TCP', [BW_PORT]);  {noi18n}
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

procedure TBwPanel.RunClick(Sender: TObject);
var
  ip: TIPv4;
  host, err: string;
begin
  if FCl <> nil then
    Exit;
  host := Trim(EPeer.Text);
  if Pos(':', host) > 0 then
    host := Copy(host, 1, Pos(':', host) - 1);
  if not StrToIp(host, ip) and not ResolveHost(host, ip) then
  begin
    Say(_('Nhập IP máy đang BẬT MÁY CHỦ ĐO.'));
    Exit;
  end;
  if not CheckScope(IpToStr(ip), Store.Settings, err) then
  begin
    Say(err);
    Exit;
  end;
  if FDemo then
  begin
    Say(_('Bản mẫu: số liệu minh hoạ.'));
    Exit;
  end;
  SaveBwPeer(Trim(EPeer.Text));
  FQueue := nil;
  case CMode.ItemIndex of
    1: FQueue := [bmUp];
    2: FQueue := [bmDown];
  else
    FQueue := [bmUp, bmDown];
  end;
  LblRes.Caption := ' ';
  NextInQueue;
end;

procedure TBwPanel.NextInQueue;
var
  host: string;
  port, i: Integer;
  ip: TIPv4;
begin
  if Length(FQueue) = 0 then
  begin
    BtnRun.Enabled := True;
    Exit;
  end;
  host := Trim(EPeer.Text);
  port := BW_PORT;
  if Pos(':', host) > 0 then
  begin
    port := StrToIntDef(Copy(host, Pos(':', host) + 1, 5), BW_PORT);
    host := Copy(host, 1, Pos(':', host) - 1);
  end;
  if not StrToIp(host, ip) then
    ResolveHost(host, ip);
  FCl := TBwClient.Create(True);
  FCl.FreeOnTerminate := False;
  FCl.Ip := ip;
  FCl.Port := port;
  FCl.Mode := FQueue[0];
  FCl.Secs := SSecs.Value;
  FLiveMode := FQueue[0];
  FLive := nil;
  for i := 0 to High(FQueue) - 1 do
    FQueue[i] := FQueue[i + 1];
  SetLength(FQueue, Length(FQueue) - 1);
  BtnRun.Enabled := False;
  Say(Format(_('Đang đo %s…'), [BwModeName(FCl.Mode)]));
  FCl.Start;
end;

procedure TBwPanel.TimerTick(Sender: TObject);
var
  i, n: Integer;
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
      Say(_('Đã mở cổng tường lửa cho máy chủ đo băng thông.'))
    else
      Say(_('Không mở được cổng tường lửa: ') + Copy(outp, 1, 200));
  end;
  if (FSrv <> nil) and IsVisible then
    UpdateSrv;
  if FCl = nil then
    Exit;
  n := FCl.LiveN;
  SetLength(FLive, n);
  for i := 0 to n - 1 do
    FLive[i] := FCl.Live[i];
  Pb.Invalidate;
  if not FCl.Finished then
    Exit;
  FCl.WaitFor;
  SetLength(FHist, Length(FHist) + 1);
  for i := High(FHist) downto 1 do
    FHist[i] := FHist[i - 1];
  FHist[0] := FCl.Res;
  if FCl.Res.Ok then
  begin
    FLive := Copy(FCl.Res.PerSec);
    LblRes.Caption := Trim(LblRes.Caption + IfThen(FCl.Res.Mode = bmUp, '   ↑ ', '   ↓ ') +
      Format('%.0f Mb/s', [FCl.Res.Mbps]));  {noi18n}
    Say(BwText(FCl.Res));
  end
  else
  begin
    Say(FCl.Res.Err);
    FQueue := nil;
  end;
  FreeAndNil(FCl);
  FillHist;
  NextInQueue;
end;

procedure TBwPanel.FillHist;
var
  i: Integer;
  it: TListItem;
begin
  Lv.Items.BeginUpdate;
  try
    Lv.Items.Clear;
    for i := 0 to High(FHist) do
    begin
      it := Lv.Items.Add;
      it.Caption := FormatDateTime('hh:nn:ss', FHist[i].When);  {noi18n}
      it.SubItems.Add(FHist[i].Peer);
      it.SubItems.Add(BwModeName(FHist[i].Mode));
      if FHist[i].Ok then
      begin
        it.SubItems.Add(FormatFloat('0.0', FHist[i].Mbps));
        it.SubItems.Add(IntToStr(FHist[i].Secs));
        it.SubItems.Add(FormatFloat('0.#', FHist[i].Bytes / 1e6) + ' MB');  {noi18n}
      end
      else
      begin
        it.SubItems.Add('–');
        it.SubItems.Add('');
        it.SubItems.Add(FHist[i].Err);
      end;
    end;
  finally
    Lv.Items.EndUpdate;
  end;
  Pb.Invalidate;
end;

procedure TBwPanel.ChartPaint(Sender: TObject);
var
  c: TCanvas;
  i, w, h, x0, bw, bh, n: Integer;
  mx: Double;
  col: TColor;
begin
  c := Pb.Canvas;
  c.Brush.Color := ClrBg;
  c.FillRect(Pb.ClientRect);
  c.Font.Name := UIFontBody;
  c.Font.Size := FS(9);
  w := Pb.ClientWidth;
  h := Pb.ClientHeight - S(22);
  n := Max(Length(FLive), SSecs.Value);
  if Length(FLive) = 0 then
  begin
    c.Font.Color := ClrMuted;
    c.TextOut(0, 0, _('Bật máy chủ đo trên một máy (nên cắm dây vào switch gần router), rồi bấm ĐO trên máy cần kiểm tra – laptop Wi-Fi, máy ở phòng xa, máy sau switch nghi lỗi.'));
    c.TextOut(0, S(22), _('Kết quả là tốc độ thật của đường đi giữa 2 máy (card, cáp, switch, Wi-Fi) – không qua Internet.'));
    Exit;
  end;
  mx := 10;
  for i := 0 to High(FLive) do
    mx := Max(mx, FLive[i]);
  mx := mx * 1.15;
  x0 := S(80);
  bw := Max(4, (w - x0) div Max(1, n));
  c.Font.Color := ClrMuted;
  c.TextOut(0, 0, Format('%.0f Mb/s', [mx]));  {noi18n}
  c.TextOut(0, h - c.TextHeight('0'), '0');
  c.TextOut(x0, h + S(4), BwModeName(FLiveMode) + ' – ' + _('Mb/s từng giây'));
  c.Pen.Color := ClrLine;
  c.Line(x0, h, w, h);
  if FLiveMode = bmUp then
    col := ClrPrimary
  else
    col := ClrOk;
  c.Brush.Color := col;
  for i := 0 to High(FLive) do
  begin
    bh := Round((h - S(4)) * FLive[i] / mx);
    if bh > 0 then
      c.FillRect(Rect(x0 + i * bw + S(2), h - bh, x0 + (i + 1) * bw - S(2), h));
  end;
end;

procedure TBwPanel.CopyClick(Sender: TObject);
var
  i: Integer;
  t: string;
begin
  t := '';
  for i := 0 to High(FHist) do
    t := t + FormatDateTime('dd"/"mm hh:nn:ss', FHist[i].When) + '  ' + BwText(FHist[i]);  {noi18n}
  Clipboard.AsText := t;
  Say(_('Đã sao chép kết quả.'));
end;

end.
