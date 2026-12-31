{ tNetKit – trang "Chất lượng đường truyền" (thẻ Giám sát): đo 3 chặng cùng lúc (mạng nội bộ · nhà mạng · Internet),
  ô số liệu từng chặng, dòng thời gian (mức chất lượng + đường độ trễ), sự cố đã khoanh vùng, kết luận + nên làm;
  xuất báo cáo HTML (gửi nhà mạng), mở kết quả đã lưu. Đo trên 1 giờ / liên tục = Pro (pfLineLong). Lõi: tnk_linequal. }
unit tnk_lqview;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, ExtCtrls, ComCtrls, Dialogs, LCLIntf, Math, StrUtils,
  Menus, Clipbrd, tnk_types, tnk_ui, tnk_combo, tnk_menu, tnk_linequal;

type
  TLineQualPanel = class(TPanel)
  private
    FTh: TLqThread;
    FQ: TLineQual;            // bản đang xem (bản sao từ luồng đo hoặc tệp đã mở)
    FVer: Integer;
    BtnStart, BtnReport, BtnMore: TTnkButton;
    CDur: TTnkCombo;
    ETg: array[TLqSeg] of TEdit;
    LblState: TLabel;
    PbCards, PbTime: TPaintBox;
    LblVerdict: TLabel;
    Lv: TListView;
    MoreMenu: TTnkPopup;
    procedure StartClick(Sender: TObject);
    procedure ReportClick(Sender: TObject);
    procedure MoreClick(Sender: TObject);
    procedure MoreOpen(Sender: TObject);
    procedure MoreFolder(Sender: TObject);
    procedure MoreCopy(Sender: TObject);
    procedure MoreJson(Sender: TObject);
    procedure CardsPaint(Sender: TObject);
    procedure TimePaint(Sender: TObject);
    procedure PanelResize(Sender: TObject);
    procedure ShowQ;
    procedure StopTh;
    function DurSec: Integer;
  public
    OnStatus: TEmitProc;
    constructor CreatePanel(AOwner: TComponent; AParent: TWinControl);
    destructor Destroy; override;
    procedure Tick;
    function Running: Boolean;
    procedure LoadDemo;
    { "Đo dài hạn…" từ Máy này: chọn sẵn 24 giờ rồi bắt đầu }
    procedure StartLong;
  end;

implementation

uses
  DateUtils, tnk_i18n, tnk_sys, tnk_model, tnk_report, tnk_pro, tnk_proform, tnk_panels, tnk_services;

type
  { giữ lần đo đang chạy + kết quả đang xem khi dựng lại cửa sổ chính (đổi ngôn ngữ / cỡ chữ) – tnk_services }
  TLqPark = class
    Th: TLqThread;
    Q: TLineQual;
    Dur: Integer;
    destructor Destroy; override;
  end;

const
  PARK_LQ = 'lqview';  {noi18n}

destructor TLqPark.Destroy;
begin
  if Th <> nil then
  begin
    Th.RequestStop;
    Th.WaitFor;
    Th.Free;
  end;
  Q.Free;
  inherited Destroy;
end;

const
  DUR_SECS: array[0..5] of Integer = (60, 300, 900, 3600, 86400, 0);

constructor TLineQualPanel.CreatePanel(AOwner: TComponent; AParent: TWinControl);
var
  bar, tb, body, cards: TPanel;
  pk: TLqPark;
  x: Integer;
  sg: TLqSeg;
  l: TLabel;
begin
  inherited Create(AOwner);
  Parent := AParent;
  Align := alClient;
  BevelOuter := bvNone;
  Color := ClrBg;
  bar := TPanel.Create(Self);
  bar.Parent := Self;
  bar.Align := alTop;
  bar.Height := S(50);
  bar.BevelOuter := bvNone;
  bar.Color := ClrBg;
  BtnStart := MkBtn(Self, bar, _('Bắt đầu đo'), 'play', bkPrimary, S(12), @StartClick);
  BtnStart.Upper := True;
  BtnStart.FitWidth;
  BtnStart.Width := BtnStart.Width + S(16);
  x := BtnStart.Left + BtnStart.Width + S(8);
  CDur := TTnkCombo.Create(Self);
  CDur.Parent := bar;
  CDur.Style := csDropDownList;
  CDur.Items.Add(_('1 phút'));
  CDur.Items.Add(_('5 phút'));
  CDur.Items.Add(_('15 phút'));
  CDur.Items.Add(_('1 giờ'));
  CDur.Items.Add(_('24 giờ') + ProSuffix);
  CDur.Items.Add(_('Liên tục (chạy nền)') + ProSuffix);
  CDur.ItemIndex := 1;
  CDur.SetBounds(x, S(10), S(200), S(30));
  CDur.Hint := _('Thời gian đo. Đo tay tới 1 giờ miễn phí; đo dài hạn / liên tục nhiều ngày là tính năng PRO.');
  CDur.ShowHint := True;
  x := CDur.Left + CDur.Width + S(8);
  BtnReport := MkBtn(Self, bar, _('Xuất báo cáo…'), 'file-down', bkLight, x, @ReportClick);
  BtnReport.Hint := _('Báo cáo HTML in được: ba chặng, dòng thời gian, sự cố – gửi kèm khi báo nhà mạng.');
  BtnReport.ShowHint := True;
  x := BtnReport.Left + BtnReport.Width + S(6);
  BtnMore := MkBtn(Self, bar, '', 'list', bkLight, x, @MoreClick);
  BtnMore.IconOnly := True;
  BtnMore.Width := S(36);
  BtnMore.Hint := _('Thao tác khác');
  BtnMore.ShowHint := True;
  x := BtnMore.Left + BtnMore.Width + S(14);
  LblState := TLabel.Create(Self);
  LblState.Parent := bar;
  LblState.ShowAccelChar := False;
  LblState.AutoSize := False;
  LblState.Anchors := [akLeft, akTop, akRight];
  LblState.SetBounds(x, S(8), bar.ClientWidth - x - S(12), S(36));
  LblState.Layout := tlCenter;
  LblState.Font.Color := ClrMuted;
  MoreMenu := TTnkPopup.Create(Self);
  MoreMenu.Items.Add(NewItem(_('Mở kết quả đã lưu…'), 0, False, True, @MoreOpen, 0, ''));
  MoreMenu.Items.Add(NewItem(_('Mở thư mục kết quả'), 0, False, True, @MoreFolder, 0, ''));
  MoreMenu.Items.Add(NewLine);
  MoreMenu.Items.Add(NewItem(_('Sao chép kết quả (chữ)'), 0, False, True, @MoreCopy, 0, ''));
  MoreMenu.Items.Add(NewItem(_('Lưu JSON…'), 0, False, True, @MoreJson, 0, ''));
  MoreMenu.SetIcons(['folder-open', 'folder', '', 'copy', 'braces']);
  { đích đo – để trống = tự tìm }
  tb := TPanel.Create(Self);
  tb.Parent := Self;
  tb.Align := alTop;
  tb.Top := bar.Top + bar.Height + 1;
  tb.Height := S(40);
  tb.BevelOuter := bvNone;
  tb.Color := ClrBg;
  x := 0;
  for sg := Low(TLqSeg) to High(TLqSeg) do
  begin
    l := TLabel.Create(Self);
    l.Parent := tb;
    l.Caption := SegShort(sg);
    l.Font.Color := ClrMuted;
    l.AutoSize := False;
    l.Alignment := taRightJustify;
    l.Layout := tlCenter;
    l.SetBounds(x, S(4), S(110), S(28));
    ETg[sg] := TEdit.Create(Self);
    ETg[sg].Parent := tb;
    ETg[sg].SetBounds(x + S(118), S(4), S(140), S(28));
    if sg = lsNet then
      ETg[sg].TextHint := '1.1.1.1'  {noi18n}
    else
      ETg[sg].TextHint := _('tự tìm');
    ETg[sg].Hint := _('Để trống = tự tìm (router của máy, hop đầu của nhà mạng qua traceroute). Gõ IP hoặc IP:cổng để đo bằng TCP.');
    ETg[sg].ShowHint := True;
    x := ETg[sg].Left + ETg[sg].Width + S(18);
  end;
  cards := TPanel.Create(Self);
  cards.Parent := Self;
  cards.Align := alTop;
  cards.Top := tb.Top + tb.Height + 1;
  cards.Height := S(108);
  cards.BevelOuter := bvNone;
  cards.Color := ClrBg;
  PbCards := TPaintBox.Create(Self);
  PbCards.Parent := cards;
  PbCards.Align := alClient;
  PbCards.OnPaint := @CardsPaint;
  body := TPanel.Create(Self);
  body.Parent := Self;
  body.Align := alTop;
  body.Top := cards.Top + cards.Height + 1;
  body.Height := S(190);
  body.BevelOuter := bvNone;
  body.Color := clWhite;
  body.BorderSpacing.Left := S(12);
  body.BorderSpacing.Right := S(12);
  PbTime := TPaintBox.Create(Self);
  PbTime.Parent := body;
  PbTime.Align := alClient;
  PbTime.OnPaint := @TimePaint;
  LblVerdict := TLabel.Create(Self);
  LblVerdict.Parent := Self;
  LblVerdict.Align := alTop;
  LblVerdict.Top := body.Top + body.Height + 1;
  LblVerdict.AutoSize := False;
  LblVerdict.WordWrap := True;
  LblVerdict.ShowAccelChar := False;
  LblVerdict.Height := S(58);
  LblVerdict.BorderSpacing.Around := S(12);
  LblVerdict.Font.Color := ClrInk;
  Lv := MkLv(Self, Self, [_('Lúc'), _('Kéo dài'), _('Vấn đề'), _('Khoanh vùng – nên làm')], [140, 110, 300, 640]);
  OnResize := @PanelResize;
  pk := TLqPark(SvcTake(PARK_LQ));
  if pk <> nil then
  begin
    FTh := pk.Th;   // lần đo vẫn chạy từ cửa sổ trước
    FQ := pk.Q;
    CDur.ItemIndex := pk.Dur;
    pk.Th := nil;
    pk.Q := nil;
    pk.Free;
    FVer := -1;
    if FTh <> nil then
    begin
      BtnStart.Caption := _('Dừng');
      BtnStart.Icon := 'square';
      BtnStart.Kind := bkWarn;
      CDur.Enabled := False;
    end;
  end;
  ShowQ;
end;

destructor TLineQualPanel.Destroy;
var
  pk: TLqPark;
begin
  if SvcRebuilding then
  begin
    pk := TLqPark.Create;
    pk.Th := FTh;
    pk.Q := FQ;
    pk.Dur := CDur.ItemIndex;
    FTh := nil;
    FQ := nil;
    SvcPark(PARK_LQ, pk);
  end;
  StopTh;
  FQ.Free;
  inherited Destroy;
end;

procedure TLineQualPanel.PanelResize(Sender: TObject);
begin
  if PbTime <> nil then
    PbTime.Parent.Height := Max(S(130), Min(S(220), ClientHeight div 3));
end;

function TLineQualPanel.Running: Boolean;
begin
  Result := FTh <> nil;
end;

function TLineQualPanel.DurSec: Integer;
begin
  Result := DUR_SECS[Max(0, CDur.ItemIndex)];
end;

procedure TLineQualPanel.StopTh;
begin
  if FTh = nil then
    Exit;
  FTh.RequestStop;
  FTh.WaitFor;
  FreeAndNil(FTh);
end;

procedure TLineQualPanel.StartClick(Sender: TObject);
var
  q: TLineQual;
  sg: TLqSeg;
  t: TLqTarget;
begin
  if FTh <> nil then
  begin
    { dừng: giữ kết quả cuối }
    FTh.RequestStop;
    FTh.WaitFor;
    FQ.Free;
    FQ := FTh.Snapshot;
    FreeAndNil(FTh);
    ShowQ;
    Exit;
  end;
  if not LqDurationAllowed(DurSec) then
  begin
    ProLockedDlg(pfLineLong);
    Exit;
  end;
  q := TLineQual.Create;
  for sg := Low(TLqSeg) to High(TLqSeg) do
    if Trim(ETg[sg].Text) <> '' then
    begin
      if not ParseLqTarget(ETg[sg].Text, t) then
      begin
        q.Free;
        MessageDlg(Format(_('Không hiểu đích: %s'), [ETg[sg].Text]), mtWarning, [mbOK], 0);
        Exit;
      end;
      t.Note := _('nhập tay');
      q.Targets[sg] := t;
    end;
  if (DurSec = 0) or (DurSec > 3600) then
    q.IntervalMs := 5000;    // dài hạn: 5 giây một vòng cho tệp gọn
  AuditLog('line-quality', Format('%ds', [DurSec]));  {noi18n}
  FTh := TLqThread.Create(q, DurSec);
  FTh.AutoSave := True;
  FVer := -1;
  BtnStart.Caption := _('Dừng');
  BtnStart.Icon := 'square';
  BtnStart.Kind := bkWarn;
  BtnStart.Invalidate;
  CDur.Enabled := False;
end;

procedure TLineQualPanel.StartLong;
begin
  if FTh <> nil then
    Exit;
  CDur.ItemIndex := 4;
  StartClick(nil);
end;

procedure TLineQualPanel.Tick;
var
  v: Integer;
begin
  if FTh = nil then
    Exit;
  v := FTh.Version;
  if v <> FVer then
  begin
    FVer := v;
    FQ.Free;
    FQ := FTh.Snapshot;
    ShowQ;
  end;
  if FTh.Finished then
  begin
    FQ.Free;
    FQ := FTh.Snapshot;
    FreeAndNil(FTh);
    ShowQ;
    if Assigned(OnStatus) then
      OnStatus(_('Đo chất lượng đường truyền xong.'));
  end;
end;

function GradeClr(G: Integer): TColor;
begin
  case G of
    0: Result := ClrOk;
    1: Result := ClrWarn;
    2: Result := ClrDanger;
  else
    Result := ClrMuted;
  end;
end;

procedure TLineQualPanel.ShowQ;
var
  ev: TLqEvents;
  i: Integer;
  it: TListItem;
  adv, vd: string;
begin
  if FTh = nil then
  begin
    BtnStart.Caption := _('Bắt đầu đo');
    BtnStart.Icon := 'play';
    BtnStart.Kind := bkPrimary;
    BtnStart.Invalidate;
    CDur.Enabled := True;
  end;
  if (FQ = nil) or (FQ.Count = 0) then
  begin
    if FTh <> nil then
      LblState.Caption := FTh.Phase
    else
      LblState.Caption := _('Đo đồng thời tới router, hop đầu của nhà mạng và Internet để biết lỗi nằm ở đâu.');
    LblVerdict.Caption := _('Chưa có số liệu – bấm BẮT ĐẦU ĐO.') + ' ' +
      _('Mẹo: đo lúc mạng đang chập chờn; mất gói ở mạng nội bộ là lỗi trong nhà (Wi-Fi, cáp, router), chỉ mất từ nhà mạng trở ra là lỗi đường truy nhập.');
    LblVerdict.Font.Color := ClrInk;
    Lv.Items.Clear;
    PbCards.Invalidate;
    PbTime.Invalidate;
    Exit;
  end;
  if FTh <> nil then
    LblState.Caption := Format(_('Đang đo… %s · %d mẫu'), [LqDurText(FQ.DurationMs), FQ.Count]) +
      IfThen(DurSec > 0, ' / ' + LqDurText(Int64(DurSec) * 1000), '')
  else
    LblState.Caption := FormatDateTime('dd"/"mm"/"yyyy hh:nn', FQ.Started) + ' · ' + LqDurText(FQ.DurationMs) +
      IfThen(FQ.Label_ <> '', ' · ' + FQ.Label_) + IfThen(FQ.ViaTcp, ' · ' + _('đo bằng TCP (hệ thống chặn ping)'));
  vd := FQ.Verdict(adv);
  LblVerdict.Caption := vd + IfThen(adv <> '', LineEnding + adv);
  ev := FQ.Events;
  if Length(ev) > 0 then
    LblVerdict.Font.Color := ClrDanger
  else
    LblVerdict.Font.Color := ClrInk;
  Lv.Items.BeginUpdate;
  try
    Lv.Items.Clear;
    for i := High(ev) downto 0 do
    begin
      it := Lv.Items.Add;
      it.Caption := FormatDateTime('dd"/"mm hh:nn:ss', IncMilliSecond(FQ.Started, ev[i].StartT));
      it.SubItems.Add(LqDurText(ev[i].EndT - ev[i].StartT));
      it.SubItems.Add(FaultName(ev[i].Fault));
      it.SubItems.Add(FaultAdvice(ev[i].Fault));
    end;
  finally
    Lv.Items.EndUpdate;
  end;
  PbCards.Invalidate;
  PbTime.Invalidate;
end;

function MsT(V: Double): string;
begin
  if V < 1 then
    Result := '< 1 ms'  {noi18n}
  else
    Result := FormatFloat('0', V) + ' ms';  {noi18n}
end;

procedure TLineQualPanel.CardsPaint(Sender: TObject);
var
  c: TCanvas;
  w, x, cw, i, g: Integer;
  sg: TLqSeg;
  st: TLqStat;
  last: Integer;
  r: TRect;
  big, sub, tg: string;
begin
  c := PbCards.Canvas;
  c.Brush.Color := ClrBg;
  c.FillRect(0, 0, PbCards.Width, PbCards.Height);
  w := PbCards.Width - S(24);
  cw := (w - S(20)) div 3;
  for sg := Low(TLqSeg) to High(TLqSeg) do
  begin
    x := S(12) + Ord(sg) * (cw + S(10));
    r := Rect(x, S(4), x + cw, PbCards.Height - S(6));
    g := -1;
    big := '–';
    sub := '';
    last := LQ_NONE;
    if (FQ <> nil) and (FQ.Count > 0) then
    begin
      st := FQ.Stat(sg);
      g := FQ.Grade(sg);
      for i := FQ.Count - 1 downto Max(0, FQ.Count - 1) do
        last := FQ.Samples[i].Ms[sg];
      if st.Got > 0 then
      begin
        big := MsT(st.Avg);
        sub := Format(_('jitter %s · mất %s%% · P95 %s'), [MsT(st.Jitter),
          FormatFloat('0.0', 100 * (st.Sent - st.Got) / Max(1, st.Sent)), MsT(st.P95)]);
      end
      else if st.Sent > 0 then
      begin
        big := _('mất');
        sub := Format(_('không trả lời (%d lần)'), [st.Sent]);
      end;
    end;
    c.Brush.Color := clWhite;
    c.Pen.Color := ClrLine;
    c.RoundRect(r, S(12), S(12));
    c.Brush.Color := GradeClr(g);
    c.Pen.Color := GradeClr(g);
    c.Rectangle(r.Left + S(1), r.Top + S(10), r.Left + S(5), r.Bottom - S(10));
    c.Brush.Style := bsClear;
    c.Font.Name := UIFontHead;
    c.Font.Style := [fsBold];
    c.Font.Size := FS(10);
    c.Font.Color := ClrInk;
    c.TextOut(r.Left + S(14), r.Top + S(8), SegName(sg));
    tg := '';
    if FQ <> nil then
      tg := FQ.Targets[sg].Host;
    if (tg = '') and (Trim(ETg[sg].Text) <> '') then
      tg := Trim(ETg[sg].Text);
    c.Font.Style := [];
    c.Font.Name := UIFontBody;
    c.Font.Size := FS(9);
    c.Font.Color := ClrMuted;
    c.TextOut(r.Right - c.TextWidth(tg) - S(12), r.Top + S(9), tg);
    c.Font.Name := UIFontHead;
    c.Font.Style := [fsBold];
    c.Font.Size := FS(20);
    c.Font.Color := GradeClr(g);
    if g < 0 then
      c.Font.Color := ClrMuted;
    c.TextOut(r.Left + S(14), r.Top + S(30), big);
    c.Font.Size := FS(9);
    c.Font.Style := [];
    c.Font.Name := UIFontBody;
    c.Font.Color := ClrMuted;
    if (FTh <> nil) and (last <> LQ_NONE) then
      c.TextOut(r.Left + S(14) + c.TextWidth('0') * 0 + S(150), r.Top + S(42),
        _('lúc này: ') + IfThen(last < 0, _('mất'), IntToStr(last) + ' ms'));  {noi18n}
    c.TextOut(r.Left + S(14), r.Bottom - S(24), sub);
    c.Brush.Style := bsSolid;
  end;
end;

procedure TLineQualPanel.TimePaint(Sender: TObject);
const
  LVC: array[-1..3] of string = ('#E2E8F0', '#3E8C66', '#F59E0B', '#EA580C', '#DC2626');  {noi18n}
var
  c: TCanvas;
  bk: TLqBuckets;
  n, i, lx, cw, y, h, chY, chH, px, py: Integer;
  sg: TLqSeg;
  bw, maxMs: Double;
  first: Boolean;
  clr: array[TLqSeg] of TColor;
begin
  c := PbTime.Canvas;
  c.Brush.Color := clWhite;
  c.FillRect(0, 0, PbTime.Width, PbTime.Height);
  c.Font.Name := UIFontBody;
  c.Font.Size := FS(9);
  lx := S(120);
  cw := PbTime.Width - lx - S(12);
  h := S(16);
  if (FQ = nil) or (FQ.Count = 0) then
  begin
    c.Font.Color := ClrMuted;
    c.TextOut(S(12), S(12), _('Dòng thời gian hiện ở đây khi bắt đầu đo.'));
    Exit;
  end;
  bk := FQ.Buckets(Max(10, Min(160, cw div S(5))));
  n := Length(bk);
  bw := cw / Max(1, n);
  y := S(8);
  for sg := Low(TLqSeg) to High(TLqSeg) do
  begin
    c.Font.Color := ClrInk;
    c.TextOut(S(10), y, SegShort(sg));
    for i := 0 to n - 1 do
    begin
      c.Brush.Color := HexToColor(LVC[bk[i].Level[sg]]);
      c.FillRect(lx + Round(i * bw), y, lx + Round((i + 1) * bw) + 1, y + h);
    end;
    c.Brush.Color := clWhite;
    Inc(y, h + S(5));
  end;
  chY := y + S(6);
  chH := PbTime.Height - chY - S(20);
  if chH < S(30) then
    Exit;
  maxMs := 10;
  for i := 0 to n - 1 do
    for sg := Low(TLqSeg) to High(TLqSeg) do
      maxMs := Max(maxMs, bk[i].Avg[sg]);
  c.Pen.Color := ClrLine;
  c.Brush.Color := HexToColor('#F8FAFC');  {noi18n}
  c.Rectangle(lx, chY, lx + cw, chY + chH);
  c.Brush.Style := bsClear;
  c.Font.Color := ClrMuted;
  c.TextOut(S(10), chY, _('Độ trễ (ms)'));
  c.TextOut(lx - c.TextWidth(FormatFloat('0', maxMs)) - S(4), chY, FormatFloat('0', maxMs));
  clr[lsLan] := HexToColor('#3d9bff');  {noi18n}
  clr[lsIsp] := HexToColor('#A855F7');  {noi18n}
  clr[lsNet] := ClrInk;
  for sg := Low(TLqSeg) to High(TLqSeg) do
  begin
    c.Pen.Color := clr[sg];
    c.Pen.Width := S(2);
    first := True;
    for i := 0 to n - 1 do
    begin
      if bk[i].Avg[sg] < 0 then
      begin
        first := True;
        Continue;
      end;
      px := lx + Round((i + 0.5) * bw);
      py := chY + chH - Round(bk[i].Avg[sg] / maxMs * (chH - S(4)));
      if first then
        c.MoveTo(px, py)
      else
        c.LineTo(px, py);
      first := False;
    end;
  end;
  c.Pen.Width := 1;
  for i := 0 to 4 do
    c.TextOut(lx + cw * i div 4 - IfThen(i = 4, S(70), IfThen(i = 0, 0, S(35))), chY + chH + S(2),
      FormatDateTime('dd"/"mm hh:nn', IncMilliSecond(FQ.Started, bk[0].T0 + (bk[n - 1].T1 - bk[0].T0) * i div 4)));
  c.Brush.Style := bsSolid;
end;

procedure TLineQualPanel.ReportClick(Sender: TObject);
var
  dlg: TSaveDialog;
  clean: Boolean;
begin
  if (FQ = nil) or (FQ.Count = 0) then
  begin
    MessageDlg(_('Chưa có số liệu – bấm BẮT ĐẦU ĐO.'), mtInformation, [mbOK], 0);
    Exit;
  end;
  dlg := TSaveDialog.Create(Self);
  try
    dlg.DefaultExt := 'html';  {noi18n}
    dlg.Filter := 'HTML (*.html)|*.html';  {noi18n}
    dlg.FileName := 'tnetkit-line-quality-' + FormatDateTime('yyyymmdd-hhnn', FQ.Started) + '.html';  {noi18n}
    if not dlg.Execute then
      Exit;
    clean := Store.Settings.ReportClean and ProAllowed(pfCleanReport);
    WriteText(dlg.FileName, ReportHtml(FQ.ReportDoc(clean, Store.Settings.ReportOrg, Store.Settings.ReportAuthor)));
    OpenDocument(dlg.FileName);
  finally
    dlg.Free;
  end;
end;

procedure TLineQualPanel.MoreClick(Sender: TObject);
var
  p: TPoint;
begin
  p := BtnMore.ClientToScreen(Point(0, BtnMore.Height));
  MoreMenu.PopUp(p.X, p.Y);
end;

function FileText(const FN: string): string;
var
  sl: TStringList;
begin
  sl := TStringList.Create;
  try
    sl.LoadFromFile(FN);
    Result := sl.Text;
  finally
    sl.Free;
  end;
end;

procedure TLineQualPanel.MoreOpen(Sender: TObject);
var
  dlg: TOpenDialog;
  q: TLineQual;
  err: string;
begin
  if FTh <> nil then
    Exit;
  dlg := TOpenDialog.Create(Self);
  try
    dlg.Filter := 'JSON (*.json)|*.json';  {noi18n}
    ForceDirectories(LineQualDir);
    dlg.InitialDir := LineQualDir;
    if not dlg.Execute then
      Exit;
    q := TLineQual.Create;
    if not q.FromJson(FileText(dlg.FileName), err) then
    begin
      q.Free;
      MessageDlg(err, mtWarning, [mbOK], 0);
      Exit;
    end;
    FQ.Free;
    FQ := q;
    ShowQ;
  finally
    dlg.Free;
  end;
end;

procedure TLineQualPanel.MoreFolder(Sender: TObject);
begin
  ForceDirectories(LineQualDir);
  OpenDocument(LineQualDir);
end;

procedure TLineQualPanel.MoreCopy(Sender: TObject);
begin
  if FQ <> nil then
    Clipboard.AsText := FQ.ToText;
end;

procedure TLineQualPanel.MoreJson(Sender: TObject);
var
  dlg: TSaveDialog;
begin
  if FQ = nil then
    Exit;
  dlg := TSaveDialog.Create(Self);
  try
    dlg.DefaultExt := 'json';  {noi18n}
    dlg.Filter := 'JSON (*.json)|*.json';  {noi18n}
    dlg.FileName := 'tnetkit-line-quality-' + FormatDateTime('yyyymmdd-hhnn', FQ.Started) + '.json';  {noi18n}
    if dlg.Execute then
      WriteText(dlg.FileName, FQ.ToJson);
  finally
    dlg.Free;
  end;
end;

procedure TLineQualPanel.LoadDemo;
begin
  FQ.Free;
  FQ := DemoLineQual;
  ShowQ;
end;

end.
