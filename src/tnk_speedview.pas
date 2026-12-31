{ tNetKit – trang Giám sát › Tốc độ Internet (TSpeedPanel): ĐO NGAY (luồng nền TSpeedThread – không chặn giao diện), ô số liệu
  tải xuống / tải lên / trễ khi có tải (bufferbloat) / % đạt gói cước 30 ngày, biểu đồ % gói cước theo giờ trong ngày (khung cao
  điểm 19–23h tô nền), lịch sử; hộp Gói cước & lịch (gói Mb/s, ngưỡng, lịch mỗi N giờ + mỗi giờ cao điểm – PRO pfSpeedSched,
  máy chủ đo); Xuất báo cáo… (mẫu gửi nhà mạng, tnk_speed.SpeedReportDoc). Lịch chạy bằng đồng hồ của trang khi app đang mở;
  cảnh báo dưới gói cước qua OnAlerts (akSpeed). Lõi: tnk_speed. }
unit tnk_speedview;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, ExtCtrls, ComCtrls, Dialogs, LCLIntf, Math, StrUtils, Clipbrd,
  tnk_types, tnk_ui, tnk_watch, tnk_panels, tnk_speed;

type
  TSpeedPanel = class(TPanel)
  private
    FCfg: TSpeedCfg;
    FHist: TSpeedResults;
    FDemo: Boolean;
    FTh: TSpeedThread;
    FVia: string;
    FTimer: TTimer;
    FNextCheck: QWord;
    FChart: TPanel;
    BtnRun, BtnCfg, BtnReport: TTnkButton;
    LblState: TLabel;
    PbCards, PbChart: TPaintBox;
    Lv: TListView;
    procedure RunClick(Sender: TObject);
    procedure CfgClick(Sender: TObject);
    procedure ReportClick(Sender: TObject);
    procedure CopyClick(Sender: TObject);
    procedure CardsPaint(Sender: TObject);
    procedure ChartPaint(Sender: TObject);
    procedure TimerTick(Sender: TObject);
    procedure PanelResize(Sender: TObject);
    procedure StartRun(const Via: string);
    procedure Fill;
    procedure Say(const Msg: string);
    function Last: Integer;
  public
    OnStatus: TEmitProc;
    OnAlerts: TAlertsEvent;
    constructor CreatePanel(AOwner: TComponent; AParent: TWinControl; ADemo: Boolean);
    destructor Destroy; override;
  end;

implementation

uses
  DateUtils, tnk_i18n, tnk_sys, tnk_model, tnk_report, tnk_pro, tnk_proform, tnk_formkit, tnk_combo, tnk_field, tnk_services;

type
  { giữ lần đo đang chạy + lịch đo khi dựng lại cửa sổ chính (đổi ngôn ngữ / cỡ chữ) – tnk_services }
  TSpeedPark = class
    Th: TSpeedThread;
    Via: string;
    NextCheck: QWord;
    destructor Destroy; override;
  end;

const
  PARK_SPEED = 'speedview';  {noi18n}

destructor TSpeedPark.Destroy;
begin
  if Th <> nil then
  begin
    Th.Meter.Stop := True;
    Th.WaitFor;
    Th.Free;
  end;
  inherited Destroy;
end;

constructor TSpeedPanel.CreatePanel(AOwner: TComponent; AParent: TWinControl; ADemo: Boolean);
var
  bar, cards, chart: TPanel;
  pk: TSpeedPark;
  x: Integer;
  b: TTnkButton;
begin
  inherited Create(AOwner);
  Parent := AParent;
  Align := alClient;
  BevelOuter := bvNone;
  Color := ClrBg;
  FDemo := ADemo;
  FCfg := TSpeedCfg.Create;
  if FDemo then
  begin
    DemoSpeedCfg(FCfg);
    FHist := DemoSpeed;
  end
  else
  begin
    FCfg.Load(SpeedCfgFile);
    FHist := SpeedLoad(30);
  end;
  bar := TPanel.Create(Self);
  bar.Parent := Self;
  bar.Align := alTop;
  bar.Height := S(50);
  bar.BevelOuter := bvNone;
  bar.Color := ClrBg;
  BtnRun := MkBtn(Self, bar, _('Đo ngay'), 'gauge', bkPrimary, S(12), @RunClick);
  BtnRun.Upper := True;
  BtnRun.FitWidth;
  BtnRun.Hint := _('Đo tải xuống, tải lên và độ trễ khi có tải bằng HTTP(S) nhiều luồng – khoảng 25 giây.');
  BtnRun.ShowHint := True;
  x := BtnRun.Left + BtnRun.Width + S(6);
  BtnCfg := MkBtn(Self, bar, _('Gói cước & lịch…'), 'calendar-clock', bkLight, x, @CfgClick);
  BtnCfg.Hint := _('Tốc độ gói cước (Mb/s), ngưỡng đạt, lịch đo tự động (PRO), máy chủ đo.');
  BtnCfg.ShowHint := True;
  x := BtnCfg.Left + BtnCfg.Width + S(6);
  BtnReport := MkBtn(Self, bar, _('Xuất báo cáo…'), 'file-down', bkLight, x, @ReportClick);
  BtnReport.Hint := _('Báo cáo HTML in được (in ra PDF từ trình duyệt): % đạt gói cước theo khung giờ, lần dưới ngưỡng, độ trễ – gửi nhà mạng.');
  BtnReport.ShowHint := True;
  x := BtnReport.Left + BtnReport.Width + S(6);
  b := MkBtn(Self, bar, '', 'copy', bkLight, x, @CopyClick);
  b.IconOnly := True;
  b.Width := S(36);
  b.Hint := _('Sao chép kết quả');
  b.ShowHint := True;
  x := b.Left + b.Width + S(14);
  LblState := TLabel.Create(Self);
  LblState.Parent := bar;
  LblState.ShowAccelChar := False;
  LblState.AutoSize := False;
  LblState.Anchors := [akLeft, akTop, akRight];
  LblState.SetBounds(x, S(8), Max(S(100), bar.ClientWidth - x - S(12)), S(36));
  LblState.Layout := tlCenter;
  LblState.WordWrap := True;
  LblState.Font.Color := ClrMuted;
  cards := TPanel.Create(Self);
  cards.Parent := Self;
  cards.Align := alTop;
  cards.Top := bar.Top + bar.Height + 1;
  cards.Height := S(96);
  cards.BevelOuter := bvNone;
  cards.Color := ClrBg;
  PbCards := TPaintBox.Create(Self);
  PbCards.Parent := cards;
  PbCards.Align := alClient;
  PbCards.OnPaint := @CardsPaint;
  chart := TPanel.Create(Self);
  chart.Parent := Self;
  chart.Align := alTop;
  chart.Top := cards.Top + cards.Height + 1;
  chart.Height := S(176);
  chart.BevelOuter := bvNone;
  chart.Color := clWhite;
  chart.BorderSpacing.Left := S(12);
  chart.BorderSpacing.Right := S(12);
  chart.BorderSpacing.Bottom := S(6);
  FChart := chart;
  PbChart := TPaintBox.Create(Self);
  PbChart.Parent := chart;
  PbChart.Align := alClient;
  PbChart.OnPaint := @ChartPaint;
  Lv := MkLv(Self, Self, [_('Lúc'), _('Tải xuống'), _('Tải lên'), _('% gói (xuống / lên)'), _('Trễ khi rảnh'), _('Trễ khi có tải'),
    _('Cách đo'), _('Máy chủ')], [130, 110, 110, 165, 105, 150, 95, 260]);
  OnResize := @PanelResize;
  FTimer := TTimer.Create(Self);
  FTimer.Interval := 300;
  FTimer.OnTimer := @TimerTick;
  FTimer.Enabled := True;
  FNextCheck := GetTickCount64 + 60000;   // lịch: kiểm tra lần đầu sau khi mở app 1 phút
  pk := TSpeedPark(SvcTake(PARK_SPEED));
  if pk <> nil then
  begin
    FTh := pk.Th;   // lần đo vẫn chạy từ cửa sổ trước
    FVia := pk.Via;
    FNextCheck := pk.NextCheck;
    pk.Th := nil;
    pk.Free;
    BtnRun.Enabled := FTh = nil;
  end;
  Fill;
end;

destructor TSpeedPanel.Destroy;
var
  pk: TSpeedPark;
begin
  if SvcRebuilding then
  begin
    pk := TSpeedPark.Create;
    pk.Th := FTh;
    pk.Via := FVia;
    pk.NextCheck := FNextCheck;
    FTh := nil;
    SvcPark(PARK_SPEED, pk);
  end;
  if FTh <> nil then
  begin
    FTh.Meter.Stop := True;
    FTh.WaitFor;
    FreeAndNil(FTh);
  end;
  FCfg.Free;
  inherited Destroy;
end;

procedure TSpeedPanel.PanelResize(Sender: TObject);
begin
  // biểu đồ co theo chiều cao: màn hình thấp (1280×620) vẫn thấy vài dòng lịch sử
  if FChart <> nil then
    FChart.Height := EnsureRange((ClientHeight - S(150)) * 45 div 100, S(92), S(200));
end;

procedure TSpeedPanel.Say(const Msg: string);
begin
  if Assigned(OnStatus) then
    OnStatus(Msg);
end;

function TSpeedPanel.Last: Integer;
begin
  Result := High(FHist);
end;

procedure TSpeedPanel.Fill;
var
  i: Integer;
  it: TListItem;
  r: TSpeedResult;
  pd, pu: Double;
begin
  Lv.Items.BeginUpdate;
  try
    Lv.Items.Clear;
    for i := High(FHist) downto Max(0, High(FHist) - 299) do
    begin
      r := FHist[i];
      it := Lv.Items.Add;
      it.Caption := FormatDateTime('dd"/"mm hh:nn', r.When);
      it.SubItems.Add(IfThen(r.Err <> '', _('lỗi'), MbpsText(r.DownMbps)));
      it.SubItems.Add(MbpsText(r.UpMbps));
      pd := PlanPct(r.DownMbps, r.DownPlan);
      pu := PlanPct(r.UpMbps, r.UpPlan);
      if pd >= 0 then
        it.SubItems.Add(FormatFloat('0', pd) + '% / ' + IfThen(pu >= 0, FormatFloat('0', pu) + '%', '–'))  {noi18n}
      else
        it.SubItems.Add('–');
      it.SubItems.Add(MsText(r.IdleMs));
      it.SubItems.Add(MsText(Max(r.LoadDownMs, r.LoadUpMs)));
      if r.Via = 'schedule' then  {noi18n}
        it.SubItems.Add(_('theo lịch'))
      else
        it.SubItems.Add(_('đo tay'));
      it.SubItems.Add(IfThen(r.Err <> '', r.Err, r.Server));
    end;
  finally
    Lv.Items.EndUpdate;
  end;
  if FTh = nil then
  begin
    if FCfg.DownPlan <= 0 then
      LblState.Caption := _('Nhập gói cước (Gói cước & lịch…) để so tốc độ đo được với tốc độ nhà mạng cam kết.')
    else if (FCfg.EveryHours > 0) or FCfg.PeakHourly then
      LblState.Caption := Format(_('Gói %s / %s · lịch: %s'), [MbpsText(FCfg.DownPlan), MbpsText(FCfg.UpPlan),
        IfThen(not ProAllowed(pfSpeedSched), _('cần PRO'), IfThen(FCfg.EveryHours > 0, Format(_('mỗi %d giờ'), [FCfg.EveryHours]), '') +
        IfThen(FCfg.PeakHourly, IfThen(FCfg.EveryHours > 0, ' + ') + _('mỗi giờ 19–23h'), ''))])
    else
      LblState.Caption := Format(_('Gói %s / %s · chưa đặt lịch đo'), [MbpsText(FCfg.DownPlan), MbpsText(FCfg.UpPlan)]);
  end;
  PbCards.Invalidate;
  PbChart.Invalidate;
end;

procedure TSpeedPanel.CardsPaint(Sender: TObject);
var
  c: TCanvas;
  w, cw, i, x, n, ok, below, g: Integer;
  r: TRect;
  big, sub, ttl: string;
  col: TColor;
  pr: TSpeedProgress;
  live: Boolean;
  lr: TSpeedResult;
  pct: Double;

  procedure Card(Idx: Integer; const ATitle, ABig, ASub: string; AColor: TColor);
  begin
    x := S(12) + Idx * (cw + S(10));
    r := Rect(x, S(4), x + cw, PbCards.Height - S(6));
    c.Brush.Style := bsSolid;
    c.Brush.Color := clWhite;
    c.Pen.Color := ClrLine;
    c.RoundRect(r, S(12), S(12));
    c.Brush.Color := AColor;
    c.Pen.Color := AColor;
    c.Rectangle(r.Left + S(1), r.Top + S(10), r.Left + S(5), r.Bottom - S(10));
    c.Brush.Style := bsClear;
    c.Font.Name := UIFontHead;
    c.Font.Style := [fsBold];
    c.Font.Size := FS(10);
    c.Font.Color := ClrInk;
    c.TextOut(r.Left + S(14), r.Top + S(8), ATitle);
    c.Font.Size := FS(19);
    c.Font.Color := AColor;
    c.TextOut(r.Left + S(14), r.Top + S(28), ABig);
    c.Font.Name := UIFontBody;
    c.Font.Style := [];
    c.Font.Size := FS(8);
    c.Font.Color := ClrMuted;
    c.TextRect(Rect(r.Left + S(14), r.Bottom - S(26), r.Right - S(8), r.Bottom - S(6)), r.Left + S(14), r.Bottom - S(24), ASub);
  end;

  function PctColor(P: Double): TColor;
  begin
    if P < 0 then
      Result := ClrPrimary
    else if P >= FCfg.OkPct then
      Result := ClrOk
    else if P >= FCfg.OkPct * 0.6 then
      Result := ClrWarn
    else
      Result := ClrDanger;
  end;

begin
  c := PbCards.Canvas;
  c.Brush.Color := ClrBg;
  c.FillRect(0, 0, PbCards.Width, PbCards.Height);
  w := PbCards.Width - S(24);
  cw := (w - S(30)) div 4;
  live := FTh <> nil;
  if live then
    pr := FTh.Meter.Progress;
  if Last >= 0 then
    lr := FHist[Last]
  else
  begin
    lr := Default(TSpeedResult);
    lr.DownMbps := -1;
    lr.UpMbps := -1;
    lr.IdleMs := -1;
    lr.LoadDownMs := -1;
    lr.LoadUpMs := -1;
  end;
  { 1. tải xuống }
  if live and (pr.Phase = 2) then
  begin
    big := MbpsText(pr.Mbps);
    sub := _('đang đo…');
    col := ClrPrimary;
  end
  else
  begin
    pct := PlanPct(lr.DownMbps, FCfg.DownPlan);
    big := MbpsText(lr.DownMbps);
    sub := IfThen(pct >= 0, Format(_('%.0f%% gói %s'), [pct, MbpsText(FCfg.DownPlan)]), IfThen(Last >= 0, _('chưa nhập gói cước'), _('chưa đo')));
    col := PctColor(pct);
    if lr.DownMbps < 0 then
      col := ClrMuted;
  end;
  Card(0, _('Tải xuống'), big, sub, col);
  { 2. tải lên }
  if live and (pr.Phase = 3) then
  begin
    big := MbpsText(pr.Mbps);
    sub := _('đang đo…');
    col := ClrPrimary;
  end
  else
  begin
    pct := PlanPct(lr.UpMbps, FCfg.UpPlan);
    big := MbpsText(lr.UpMbps);
    sub := IfThen(pct >= 0, Format(_('%.0f%% gói %s'), [pct, MbpsText(FCfg.UpPlan)]), IfThen(Last >= 0, _('chưa nhập gói cước'), _('chưa đo')));
    col := PctColor(pct);
    if lr.UpMbps < 0 then
      col := ClrMuted;
  end;
  Card(1, _('Tải lên'), big, sub, col);
  { 3. độ trễ khi có tải }
  if live and (pr.Phase >= 1) and (pr.Phase <= 3) then
  begin
    big := IfThen(pr.LoadMs >= 0, MsText(pr.LoadMs), '…');
    sub := _('trễ trên kết nối riêng khi đang tải');
    col := ClrPrimary;
  end
  else
  begin
    g := BloatGrade(lr);
    big := MsText(Max(lr.LoadDownMs, lr.LoadUpMs));
    sub := Format(_('khi rảnh %s · %s'), [MsText(lr.IdleMs), IfThen(g >= 0, BloatText(Min(g, 1)), '–')]);
    case g of
      0: col := ClrOk;
      1: col := ClrWarn;
      2: col := ClrDanger;
    else
      col := ClrMuted;
    end;
  end;
  Card(2, _('Trễ khi có tải'), big, sub, col);
  { 4. 30 ngày }
  n := 0;
  ok := 0;
  below := 0;
  for i := 0 to High(FHist) do
    if (FHist[i].Err = '') and (FHist[i].DownPlan > 0) then
    begin
      Inc(n);
      if SpeedOk(FHist[i], FCfg.OkPct) then
        Inc(ok)
      else
        Inc(below);
    end;
  ttl := _('30 ngày');
  if n > 0 then
  begin
    big := FormatFloat('0', ok * 100 / n) + '%';  {noi18n}
    sub := Format(_('%d/%d lần đạt ngưỡng %d%%'), [ok, n, FCfg.OkPct]);
    if ok * 100 >= 80 * n then
      col := ClrOk
    else if ok * 100 >= 50 * n then
      col := ClrWarn
    else
      col := ClrDanger;
  end
  else
  begin
    big := '–';
    sub := _('chưa có lần đo so với gói cước');
    col := ClrMuted;
  end;
  Card(3, ttl, big, sub, col);
end;

procedure TSpeedPanel.ChartPaint(Sender: TObject);
var
  c: TCanvas;
  h: array[0..23] of TSpeedAgg;
  i, j, n, l, t, b, cw, x, y0, yv, wbar: Integer;
  sd, su, pd, pu, maxP: Double;
  nd, nu: Integer;

  function Y(P: Double): Integer;
  begin
    Result := y0 - Round(Min(P, maxP) * (y0 - t) / maxP);
  end;

begin
  c := PbChart.Canvas;
  c.Brush.Color := clWhite;
  c.FillRect(0, 0, PbChart.Width, PbChart.Height);
  SpeedByHour(FHist, FCfg.OkPct, h);
  l := S(46);
  t := S(28);
  b := S(22);
  y0 := PbChart.Height - b;
  cw := Max(S(8), (PbChart.Width - l - S(14)) div 24);
  maxP := 120;
  c.Font.Name := UIFontHead;
  c.Font.Style := [fsBold];
  c.Font.Size := FS(9);
  c.Font.Color := ClrInk;
  c.Brush.Style := bsClear;
  c.TextOut(S(10), S(6), _('% gói cước theo giờ trong ngày'));
  c.Font.Name := UIFontBody;
  c.Font.Style := [];
  c.Font.Size := FS(8);
  c.Font.Color := ClrMuted;
  x := S(10) + c.TextWidth(_('% gói cước theo giờ trong ngày')) + S(150);
  c.Brush.Style := bsSolid;
  c.Brush.Color := ClrPrimary;
  c.FillRect(x, S(10), x + S(10), S(20));
  c.Brush.Style := bsClear;
  c.TextOut(x + S(14), S(7), _('tải xuống'));
  x := x + S(14) + c.TextWidth(_('tải xuống')) + S(14);
  c.Brush.Style := bsSolid;
  c.Brush.Color := $00ED3A7C;   // tím #7C3AED (BGR)
  c.FillRect(x, S(10), x + S(10), S(20));
  c.Brush.Style := bsClear;
  c.TextOut(x + S(14), S(7), _('tải lên'));
  x := x + S(14) + c.TextWidth(_('tải lên')) + S(14);
  c.Brush.Style := bsSolid;
  c.Brush.Color := $00C7F3FE;   // vàng nhạt #FEF3C7
  c.FillRect(x, S(10), x + S(10), S(20));
  c.Brush.Style := bsClear;
  c.TextOut(x + S(14), S(7), _('cao điểm 19–23h'));
  // khung cao điểm
  c.Brush.Style := bsSolid;
  c.Brush.Color := $00C7F3FE;
  c.FillRect(l + SPEED_PEAK_FROM * cw, t, l + SPEED_PEAK_TO * cw, y0);
  c.Brush.Style := bsClear;
  c.Pen.Color := ClrLine;
  for i := 0 to 4 do
  begin
    if (y0 - t < S(90)) and Odd(i) then
      Continue;   // biểu đồ thấp: vạch 0 · 60 · 120%
    yv := Y(i * 30);
    c.Line(l, yv, l + 24 * cw, yv);
    c.TextOut(l - c.TextWidth(IntToStr(i * 30) + '%') - S(6), yv - c.TextHeight('0') div 2, IntToStr(i * 30) + '%');  {noi18n}
  end;
  n := 0;
  wbar := Max(S(2), cw div 2 - S(3));
  for i := 0 to 23 do
  begin
    x := l + i * cw;
    if i mod 3 = 0 then
      c.TextOut(x + cw div 2 - c.TextWidth(IntToStr(i) + 'h') div 2, y0 + S(4), IntToStr(i) + 'h');  {noi18n}
    if h[i].N = 0 then
      Continue;
    Inc(n);
    sd := 0;
    su := 0;
    nd := 0;
    nu := 0;
    for j := 0 to High(FHist) do
      if HourOf(FHist[j].When) = i then
      begin
        pd := PlanPct(FHist[j].DownMbps, FHist[j].DownPlan);
        pu := PlanPct(FHist[j].UpMbps, FHist[j].UpPlan);
        if pd >= 0 then
        begin
          sd := sd + pd;
          Inc(nd);
        end;
        if pu >= 0 then
        begin
          su := su + pu;
          Inc(nu);
        end;
      end;
    c.Brush.Style := bsSolid;
    if nd > 0 then
    begin
      c.Brush.Color := ClrPrimary;
      c.FillRect(x + S(2), Y(sd / nd), x + S(2) + wbar, y0);
    end;
    if nu > 0 then
    begin
      c.Brush.Color := $00ED3A7C;
      c.FillRect(x + S(2) + wbar + S(1), Y(su / nu), x + S(3) + 2 * wbar, y0);
    end;
    c.Brush.Style := bsClear;
  end;
  // ngưỡng
  yv := Y(FCfg.OkPct);
  c.Pen.Color := ClrDanger;
  c.Pen.Style := psDash;
  c.Line(l, yv, l + 24 * cw, yv);
  c.Pen.Style := psSolid;
  c.Font.Color := ClrDanger;
  c.TextOut(l + 24 * cw - c.TextWidth(IntToStr(FCfg.OkPct) + '%') - S(2), yv - c.TextHeight('0') - S(1), IntToStr(FCfg.OkPct) + '%');  {noi18n}
  if n = 0 then
  begin
    c.Font.Color := ClrMuted;
    c.Font.Size := FS(9);
    c.TextOut(l + S(20), t + (y0 - t) div 2 - S(8),
      IfThen(FCfg.DownPlan <= 0, _('Nhập gói cước rồi đo vài lần (hoặc đặt lịch) để thấy giờ nào mạng chậm.'), _('Chưa có lần đo.')));
  end;
end;

procedure TSpeedPanel.StartRun(const Via: string);
begin
  if FTh <> nil then
    Exit;
  if FDemo then
  begin
    Say(_('Bản mẫu: dữ liệu minh hoạ, không đo mạng thật.'));
    Exit;
  end;
  FVia := Via;
  AuditLog('speedtest', FCfg.ServerUrl + ' (' + Via + ')');  {noi18n}
  FTh := TSpeedThread.Create(FCfg.ServerUrl, FCfg.Streams, FCfg.Seconds);
  BtnRun.Enabled := False;
  LblState.Caption := _('Đang đo độ trễ khi rảnh…');
end;

procedure TSpeedPanel.RunClick(Sender: TObject);
begin
  StartRun('manual');  {noi18n}
end;

procedure TSpeedPanel.TimerTick(Sender: TObject);
var
  pr: TSpeedProgress;
  r: TSpeedResult;
  al: TAlertArray;
begin
  if FTh <> nil then
  begin
    if not FTh.Finished then
    begin
      pr := FTh.Meter.Progress;
      case pr.Phase of
        1: LblState.Caption := _('Đang đo độ trễ khi rảnh…');
        2: LblState.Caption := Format(_('Đang đo tải xuống… %d%% · %s'), [pr.Pct, MbpsText(pr.Mbps)]);
        3: LblState.Caption := Format(_('Đang đo tải lên… %d%% · %s'), [pr.Pct, MbpsText(pr.Mbps)]);
      end;
      PbCards.Invalidate;
      Exit;
    end;
    r := FTh.Res;
    FreeAndNil(FTh);
    BtnRun.Enabled := True;
    r.DownPlan := FCfg.DownPlan;
    r.UpPlan := FCfg.UpPlan;
    r.Via := FVia;
    if (r.DownMbps >= 0) or (r.UpMbps >= 0) then
    begin
      SpeedAppend(r);
      SetLength(FHist, Length(FHist) + 1);
      FHist[High(FHist)] := r;
    end;
    al := nil;
    if FVia = 'schedule' then  {noi18n}
    begin
      FCfg.LastRun := Now;
      al := SpeedScheduleAlerts(FCfg, r);
      FCfg.Save(SpeedCfgFile);
    end;
    Fill;
    if r.Err <> '' then
      LblState.Caption := _('Lỗi: ') + r.Err
    else
      LblState.Caption := Format(_('Xong: tải xuống %s · tải lên %s · trễ khi có tải %s'), [MbpsText(r.DownMbps), MbpsText(r.UpMbps),
        MsText(Max(r.LoadDownMs, r.LoadUpMs))]) + IfThen((r.DownPlan > 0) and not SpeedOk(r, FCfg.OkPct),
        ' · ' + Format(_('dưới %d%% gói cước'), [FCfg.OkPct]), '');
    Say(LblState.Caption);
    if (Length(al) > 0) and Assigned(OnAlerts) then
      OnAlerts(al, _('Tốc độ Internet'));
    Exit;
  end;
  { lịch đo (PRO) – mỗi 30 giây kiểm tra }
  if FDemo or (GetTickCount64 < FNextCheck) then
    Exit;
  FNextCheck := GetTickCount64 + 30000;
  if ProAllowed(pfSpeedSched) and SpeedDue(FCfg, Now) then
    StartRun('schedule');  {noi18n}
end;

procedure TSpeedPanel.CfgClick(Sender: TObject);
const
  EVERY: array[0..6] of Integer = (0, 1, 2, 3, 6, 12, 24);
var
  f: TKitDlg;
  eD, eU, eIsp, eAcc, eSrv: TEdit;
  sOk, sStr, sSec: TTnkSpin;
  cEv: TTnkCombo;
  kPeak: TCheckBox;
  i, ev: Integer;
  d, u: Double;
  fs: TFormatSettings;
begin
  fs := DefaultFormatSettings;
  fs.DecimalSeparator := '.';
  f := TKitDlg.Make(Self, _('Gói cước & lịch đo'), 600);
  try
    f.Lbl(_('Gói cước'), False, True);
    eD := f.Edit(_('Tải xuống (Mb/s)'), _('VD 300'), IfThen(FCfg.DownPlan > 0, FloatToStr(FCfg.DownPlan, fs), ''));
    eU := f.Edit(_('Tải lên (Mb/s)'), _('VD 300'), IfThen(FCfg.UpPlan > 0, FloatToStr(FCfg.UpPlan, fs), ''));
    eIsp := f.Edit(_('Nhà mạng / tên gói'), _('VD FTTH 300 Mb/s'), FCfg.Isp);
    eAcc := f.Edit(_('Mã thuê bao'), _('chỉ in trong báo cáo'), FCfg.Account);
    sOk := f.Spin(_('Ngưỡng đạt (% gói)'), 10, 100, FCfg.OkPct);
    f.Lbl(_('Mặc định 80%: FCC (Measuring Broadband America) coi là đạt khi tốc độ từ 80% gói cước trở lên.'), True);
    f.Lbl(_('Lịch đo tự động') + ProSuffix, False, True);
    cEv := f.Combo(_('Đo theo lịch'), [_('Tắt'), _('Mỗi giờ'), _('Mỗi 2 giờ'), _('Mỗi 3 giờ'), _('Mỗi 6 giờ'), _('Mỗi 12 giờ'), _('Mỗi ngày')], 0);
    for i := 0 to High(EVERY) do
      if EVERY[i] = FCfg.EveryHours then
        cEv.ItemIndex := i;
    kPeak := f.Chk(_('Đo thêm mỗi giờ trong khung cao điểm 19–23h'), FCfg.PeakHourly);
    f.Lbl(_('Chạy khi tNetKit đang mở (hoặc --agent / Task Scheduler gọi --speed-run-due). Báo khi 2 lần liên tiếp dưới ngưỡng.'), True);
    f.Lbl(_('Máy chủ đo'), False, True);
    eSrv := f.Edit(_('Địa chỉ'), SPEED_DEF_SERVER, FCfg.Server);
    sStr := f.Spin(_('Luồng song song'), 1, 16, FCfg.Streams);
    sSec := f.Spin(_('Giây mỗi chiều'), 3, 60, FCfg.Seconds);
    f.Lbl(_('Máy chủ cần điểm cuối __down?bytes= và __up (như speed.cloudflare.com).') + ' ' +
      _('Mỗi lần đo dùng khoảng tốc độ × thời gian dữ liệu – VD 100 Mb/s × 10 giây ≈ 125 MB mỗi chiều: cẩn thận với gói 4G / 5G giới hạn dung lượng.'), True);
    if not f.Run(_('Lưu'), 'save') then
      Exit;
    if Trim(eD.Text) = '' then
    begin
      d := 0;
      u := 0;
    end
    else if not ParsePlan(Trim(eD.Text) + '/' + IfThen(Trim(eU.Text) <> '', Trim(eU.Text), Trim(eD.Text)), d, u) then
    begin
      MessageDlg(_('Tốc độ gói cước không hợp lệ (số Mb/s, VD 300).'), mtWarning, [mbOK], 0);
      Exit;
    end;
    ev := EVERY[Max(0, cEv.ItemIndex)];
    if ((ev > 0) or kPeak.Checked) and not ProAllowed(pfSpeedSched) and not FDemo then
    begin
      ProLockedDlg(pfSpeedSched);
      ev := 0;
      kPeak.Checked := False;
    end;
    FCfg.DownPlan := d;
    FCfg.UpPlan := u;
    FCfg.Isp := Trim(eIsp.Text);
    FCfg.Account := Trim(eAcc.Text);
    FCfg.OkPct := sOk.Value;
    FCfg.EveryHours := ev;
    FCfg.PeakHourly := kPeak.Checked;
    if (Trim(eSrv.Text) = '') or StartsText('http://', Trim(eSrv.Text)) or StartsText('https://', Trim(eSrv.Text)) then  {noi18n}
      FCfg.Server := Trim(eSrv.Text);
    FCfg.Streams := sStr.Value;
    FCfg.Seconds := sSec.Value;
    if not FDemo then
      FCfg.Save(SpeedCfgFile);
    AuditLog('speed-schedule', Format('every=%d peak=%s', [FCfg.EveryHours, BoolToStr(FCfg.PeakHourly, True)]));  {noi18n}
    Fill;
  finally
    f.Free;
  end;
end;

procedure TSpeedPanel.ReportClick(Sender: TObject);
var
  dlg: TSaveDialog;
  clean: Boolean;
begin
  if Length(FHist) = 0 then
  begin
    MessageDlg(_('Chưa có lần đo nào – bấm ĐO NGAY.'), mtInformation, [mbOK], 0);
    Exit;
  end;
  dlg := TSaveDialog.Create(Self);
  try
    dlg.DefaultExt := 'html';  {noi18n}
    dlg.Filter := 'HTML (*.html)|*.html';  {noi18n}
    dlg.FileName := 'tnetkit-internet-speed-' + FormatDateTime('yyyymmdd', Now) + '.html';  {noi18n}
    if not dlg.Execute then
      Exit;
    clean := Store.Settings.ReportClean and ProAllowed(pfCleanReport);
    WriteText(dlg.FileName, ReportHtml(SpeedReportDoc(FHist, FCfg, 30, clean, Store.Settings.ReportOrg, Store.Settings.ReportAuthor)));
    OpenDocument(dlg.FileName);
  finally
    dlg.Free;
  end;
end;

procedure TSpeedPanel.CopyClick(Sender: TObject);
var
  t: string;
begin
  t := '';
  if Last >= 0 then
    t := SpeedResultText(FHist[Last], FCfg.OkPct) + LineEnding + LineEnding;
  Clipboard.AsText := t + SpeedSummaryText(FHist, FCfg);
  Say(_('Đã sao chép kết quả.'));
end;

end.
