{ tNetKit – Công cụ › Kiểm tra email tên miền (TMailPanel, nhóm Chẩn đoán, TNK_TOOL=13): nhập tên miền hoặc địa chỉ email
  (+ selector DKIM nếu biết) → kiểm tra MX, SPF, DKIM, DMARC, MTA-STS, TLS-RPT, BIMI ở luồng nền (lõi tnk_mailcheck),
  điểm / hạng + thẻ điểm từng mục, bảng phát hiện có mức, khung chi tiết + cách sửa (bản ghi gợi ý, chép được). }
unit tnk_mailview;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, ExtCtrls, ComCtrls, Math, StrUtils,
  tnk_types, tnk_ui, tnk_field, tnk_mailcheck;

type
  TMailThread = class(TThread)
  protected
    procedure Execute; override;
  public
    Domain, Sel: string;
    Res: TMailCheck;
  end;

  TMailPanel = class(TPanel)
  private
    FTh: TMailThread;
    FRes: TMailCheck;
    FHave: Boolean;
    FDemo: Boolean;
    FTimer: TTimer;
    EDomain, ESel: TEdit;
    BtnRun: TTnkButton;
    Pb: TPaintBox;
    Lv: TListView;
    MDetail: StdCtrls.TMemo;   // không dùng lớp chèn tnk_field (ô căn alClient – khung bo tròn không theo)
    procedure RunClick(Sender: TObject);
    procedure CopyClick(Sender: TObject);
    procedure CopyFixClick(Sender: TObject);
    procedure EdKey(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure TimerTick(Sender: TObject);
    procedure ScorePaint(Sender: TObject);
    procedure LvSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
    procedure LvDraw(Sender: TCustomListView; Item: TListItem; SubItem: Integer; State: TCustomDrawState;
      var DefaultDraw: Boolean);
    procedure Fill;
    procedure Say(const Msg: string);
  public
    OnStatus: TEmitProc;
    constructor CreatePanel(AOwner: TComponent; AParent: TWinControl; ADemo: Boolean);
    destructor Destroy; override;
    { mở sẵn với tên miền (extension / Tra cứu / app khác gọi) }
    procedure Check(const Domain: string);
  end;

function MailLevelColor(L: Integer): TColor;

implementation

uses
  Clipbrd, tnk_i18n, tnk_panels;

function MailLevelColor(L: Integer): TColor;
begin
  case L of
    0: Result := ClrOk;
    1: Result := ClrPrimary;
    2: Result := ClrWarn;
  else
    Result := ClrDanger;
  end;
end;

procedure TMailThread.Execute;
begin
  try
    Res := MailCheck(Domain, Sel, '');
  except
    on E: Exception do
    begin
      Res := Default(TMailCheck);
      Res.Domain := Domain;
      Res.Err := E.Message;
    end;
  end;
end;

constructor TMailPanel.CreatePanel(AOwner: TComponent; AParent: TWinControl; ADemo: Boolean);
var
  bar, bottom, tb: TPanel;
  b: TTnkButton;
  x: Integer;
  sp: TSplitter;
begin
  inherited Create(AOwner);
  Parent := AParent;
  Align := alClient;
  BevelOuter := bvNone;
  Color := ClrBg;
  FDemo := ADemo;
  bar := TPanel.Create(Self);
  bar.Parent := Self;
  bar.Align := alTop;
  bar.Height := S(52);
  bar.BevelOuter := bvNone;
  bar.Color := clWhite;
  EDomain := TEdit.Create(Self);
  EDomain.Parent := bar;
  EDomain.SetBounds(S(14), S(12), S(300), S(28));
  EDomain.TextHint := _('Tên miền hoặc địa chỉ email, VD congty.vn, ban@congty.vn');
  EDomain.OnKeyDown := @EdKey;
  ESel := TEdit.Create(Self);
  ESel.Parent := bar;
  ESel.SetBounds(EDomain.Left + EDomain.Width + S(8), S(12), S(190), S(28));
  ESel.TextHint := _('Selector DKIM (nếu biết)');
  ESel.Hint := _('Thẻ s= trong tiêu đề DKIM-Signature của một thư đã gửi. Bỏ trống: thử các selector phổ biến (google, selector1, default…).');
  ESel.ShowHint := True;
  ESel.OnKeyDown := @EdKey;
  x := ESel.Left + ESel.Width + S(10);
  BtnRun := MkBtn(Self, bar, _('Kiểm tra'), 'mail-check', bkPrimary, x, @RunClick);
  BtnRun.Upper := True;
  BtnRun.FitWidth;
  BtnRun.Top := S(9);
  x := BtnRun.Left + BtnRun.Width + S(6);
  b := MkBtn(Self, bar, '', 'copy', bkLight, x, @CopyClick);
  b.IconOnly := True;
  b.Width := S(36);
  b.Top := S(9);
  b.Hint := _('Sao chép báo cáo');
  b.ShowHint := True;
  // điểm + thẻ từng mục
  Pb := TPaintBox.Create(Self);
  Pb.Parent := Self;
  Pb.Align := alTop;
  Pb.Top := bar.Top + bar.Height + 1;
  Pb.Height := S(84);
  Pb.OnPaint := @ScorePaint;
  // chi tiết (bên phải – màn thấp 1280×620 vẫn thấy cả bảng lẫn cách sửa)
  bottom := TPanel.Create(Self);
  bottom.Parent := Self;
  bottom.Align := alRight;
  bottom.Width := S(430);
  bottom.BevelOuter := bvNone;
  bottom.Color := ClrBg;
  sp := TSplitter.Create(Self);
  sp.Parent := Self;
  sp.Align := alRight;
  sp.Left := bottom.Left - 1;
  tb := TPanel.Create(Self);
  tb.Parent := bottom;
  tb.Align := alBottom;
  tb.Height := S(46);
  tb.BevelOuter := bvNone;
  tb.Color := ClrBg;
  b := MkBtn(Self, tb, _('Chép cách sửa'), 'clipboard-copy', bkLight, 0, @CopyFixClick);
  b.Top := S(4);
  b.Hint := _('Chép bản ghi / cách sửa của mục đang chọn – dán vào trang quản lý DNS.');
  b.ShowHint := True;
  MDetail := StdCtrls.TMemo.Create(Self);
  MDetail.Parent := bottom;
  MDetail.Align := alClient;
  MDetail.BorderSpacing.Right := S(12);
  MDetail.BorderSpacing.Top := S(2);
  MDetail.ReadOnly := True;
  MDetail.ScrollBars := ssAutoVertical;
  MDetail.WordWrap := True;
  MDetail.Font.Name := UIFontBody;
  MDetail.Font.Size := FS(9);
  MDetail.Color := clWhite;
  Lv := MkLv(Self, Self, [_('Mục'), _('Mức'), _('Kết quả')], [80, 90, 420]);
  Lv.OnSelectItem := @LvSelect;
  Lv.OnCustomDrawSubItem := @LvDraw;
  Lv.Parent.BorderSpacing.Left := S(12);
  Lv.Parent.BorderSpacing.Bottom := S(12);
  FTimer := TTimer.Create(Self);
  FTimer.Interval := 250;
  FTimer.OnTimer := @TimerTick;
  FTimer.Enabled := False;
  MDetail.Lines.Text := _('Kiểm tra cấu hình email của tên miền theo chuẩn: MX, SPF (RFC 7208), DKIM (RFC 6376 / 8301), DMARC (RFC 7489), MTA-STS (RFC 8461), TLS-RPT (RFC 8460), BIMI.') +
    LineEnding + _('Chỉ đọc bản ghi DNS công khai qua máy chủ DNS của máy này và tải chính sách MTA-STS qua HTTPS – không gửi thư, không dò hộp thư.');
  if FDemo then
  begin
    EDomain.Text := 'example.com';  {noi18n}
    FRes := DemoMailCheck;
    FHave := True;
    Fill;
  end;
end;

destructor TMailPanel.Destroy;
begin
  if FTh <> nil then
  begin
    FTh.WaitFor;
    FreeAndNil(FTh);
  end;
  inherited Destroy;
end;

procedure TMailPanel.Say(const Msg: string);
begin
  if Assigned(OnStatus) then
    OnStatus(Msg);
end;

procedure TMailPanel.EdKey(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key = 13 then
  begin
    Key := 0;
    RunClick(nil);
  end;
end;

procedure TMailPanel.Check(const Domain: string);
begin
  EDomain.Text := Domain;
  RunClick(nil);
end;

procedure TMailPanel.RunClick(Sender: TObject);
var
  d: string;
begin
  if FTh <> nil then
    Exit;
  d := MailDomainOf(EDomain.Text);
  if d = '' then
  begin
    Say(_('Nhập tên miền (VD congty.vn) hoặc một địa chỉ email.'));
    Exit;
  end;
  if FDemo then
  begin
    Say(_('Bản mẫu: số liệu minh hoạ.'));
    Exit;
  end;
  FTh := TMailThread.Create(True);
  FTh.FreeOnTerminate := False;
  FTh.Domain := d;
  FTh.Sel := Trim(ESel.Text);
  BtnRun.Enabled := False;
  BtnRun.Caption := _('Đang kiểm tra…');
  BtnRun.FitWidth;
  Say(Format(_('Đang kiểm tra email của %s…'), [d]));
  FTh.Start;
  FTimer.Enabled := True;
end;

procedure TMailPanel.TimerTick(Sender: TObject);
begin
  if (FTh = nil) or not FTh.Finished then
    Exit;
  FTimer.Enabled := False;
  FTh.WaitFor;
  FRes := FTh.Res;
  FreeAndNil(FTh);
  FHave := True;
  BtnRun.Enabled := True;
  BtnRun.Caption := _('Kiểm tra');
  BtnRun.FitWidth;
  Fill;
  if FRes.Ok then
    Say(Format(_('Email %s: %d/100 – hạng %s.'), [FRes.Domain, FRes.Score, FRes.Grade]))
  else
    Say(FRes.Err);
end;

procedure TMailPanel.Fill;
var
  i: Integer;
  it: TListItem;
  a: TMailArea;
begin
  Lv.Items.BeginUpdate;
  try
    Lv.Items.Clear;
    if FHave and FRes.Ok then
      for a := Low(TMailArea) to High(TMailArea) do
        for i := 0 to High(FRes.Findings) do
          if FRes.Findings[i].Area = a then
          begin
            it := Lv.Items.Add;
            it.Caption := MailAreaName(a);
            it.SubItems.Add(MailLevelName(FRes.Findings[i].Level));
            it.SubItems.Add(FRes.Findings[i].Title);
            it.Data := Pointer(PtrInt(i + 1));
          end;
  finally
    Lv.Items.EndUpdate;
  end;
  if FHave and not FRes.Ok then
    MDetail.Lines.Text := _('Lỗi: ') + FRes.Err
  else if Lv.Items.Count > 0 then
  begin
    // chọn mục nặng nhất đầu tiên
    for i := 0 to Lv.Items.Count - 1 do
      if FRes.Findings[PtrInt(Lv.Items[i].Data) - 1].Level = MailWorst(FRes) then
      begin
        Lv.Items[i].Selected := True;
        Lv.Items[i].MakeVisible(False);
        Break;
      end;
  end;
  Pb.Invalidate;
end;

procedure TMailPanel.LvSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
var
  f: TMailFinding;
  t: string;
begin
  if not Selected or (Item = nil) or (Item.Data = nil) then
    Exit;
  f := FRes.Findings[PtrInt(Item.Data) - 1];
  t := MailAreaName(f.Area) + ' · ' + MailLevelName(f.Level) + LineEnding + f.Title;
  if f.Detail <> '' then
    t := t + LineEnding + LineEnding + f.Detail;
  if f.Fix <> '' then
    t := t + LineEnding + LineEnding + _('Cách sửa:') + LineEnding + f.Fix;
  MDetail.Lines.Text := t;
end;

procedure TMailPanel.LvDraw(Sender: TCustomListView; Item: TListItem; SubItem: Integer; State: TCustomDrawState;
  var DefaultDraw: Boolean);
begin
  DefaultDraw := True;
  Sender.Canvas.Font.Style := [];
  Sender.Canvas.Font.Color := ClrText;
  if (SubItem = 1) and (Item.Data <> nil) then
  begin
    Sender.Canvas.Font.Style := [fsBold];
    Sender.Canvas.Font.Color := MailLevelColor(FRes.Findings[PtrInt(Item.Data) - 1].Level);
  end;
end;

procedure TMailPanel.ScorePaint(Sender: TObject);
var
  c: TCanvas;
  a: TMailArea;
  x, w, h, sc, lvl, i, bw: Integer;
  col: TColor;
  t: string;
begin
  c := Pb.Canvas;
  c.Brush.Color := ClrBg;
  c.FillRect(Pb.ClientRect);
  h := Pb.ClientHeight;
  c.Font.Name := UIFontBody;
  if not FHave or not FRes.Ok then
  begin
    c.Font.Size := FS(10);
    c.Font.Color := ClrMuted;
    c.TextOut(S(14), S(14), _('Kết quả: điểm 0–100 và hạng A–F, mỗi mục một thẻ – bấm từng dòng để xem cách sửa.'));
    Exit;
  end;
  // hạng
  if FRes.Score >= 75 then
    col := ClrOk
  else if FRes.Score >= 50 then
    col := ClrWarn
  else
    col := ClrDanger;
  c.Brush.Color := col;
  c.Pen.Color := col;
  c.Ellipse(S(14), S(10), S(14) + h - S(20), h - S(10));
  c.Font.Name := UIFontHead;
  c.Font.Size := FS(20);
  c.Font.Style := [fsBold];
  c.Font.Color := clWhite;
  c.Brush.Style := bsClear;
  t := FRes.Grade;
  c.TextOut(S(14) + (h - S(20) - c.TextWidth(t)) div 2, (h - c.TextHeight(t)) div 2, t);
  x := S(14) + h - S(10);
  c.Font.Size := FS(13);
  c.Font.Color := ClrInk;
  c.TextOut(x, S(14), Format('%d/100', [FRes.Score]));  {noi18n}
  c.Font.Name := UIFontBody;
  c.Font.Size := FS(9);
  c.Font.Style := [];
  c.Font.Color := ClrMuted;
  c.TextOut(x, S(44), FRes.Domain);
  x := x + Max(c.TextWidth(FRes.Domain), S(90)) + S(18);
  // thẻ từng mục: rộng theo chữ dài nhất (tên mục / "điểm · mức")
  c.Font.Size := FS(9);
  c.Font.Style := [fsBold];
  bw := S(96);
  for a := Low(TMailArea) to High(TMailArea) do
    for i := 0 to 3 do
      bw := Max(bw, c.TextWidth('100 · ' + MailLevelName(i)) + S(24));  {noi18n}
  w := Pb.ClientWidth;
  for a := Low(TMailArea) to High(TMailArea) do
  begin
    if x + bw > w - S(8) then
      Break;
    sc := FRes.AreaScore[a];
    lvl := -1;
    for i := 0 to High(FRes.Findings) do
      if FRes.Findings[i].Area = a then
        lvl := Max(lvl, FRes.Findings[i].Level);
    if lvl < 0 then
      Continue;
    col := MailLevelColor(lvl);
    c.Brush.Style := bsSolid;
    c.Brush.Color := clWhite;
    c.Pen.Color := ClrLine;
    c.RoundRect(x, S(10), x + bw, h - S(10), S(10), S(10));
    c.Brush.Color := col;
    c.Pen.Color := col;
    c.FillRect(Rect(x, S(14), x + S(4), h - S(14)));
    c.Brush.Style := bsClear;
    c.Font.Name := UIFontHead;
    c.Font.Size := FS(10);
    c.Font.Style := [fsBold];
    c.Font.Color := ClrInk;
    c.TextOut(x + S(12), S(16), MailAreaName(a));
    c.Font.Name := UIFontBody;
    c.Font.Size := FS(9);
    c.Font.Style := [fsBold];
    c.Font.Color := col;
    if sc >= 0 then
      t := Format('%d · %s', [sc, MailLevelName(lvl)])  {noi18n}
    else
      t := MailLevelName(lvl);
    c.TextOut(x + S(12), S(42), t);
    x := x + bw + S(8);
  end;
  c.Font.Style := [];
end;

procedure TMailPanel.CopyClick(Sender: TObject);
begin
  if not FHave then
    Exit;
  Clipboard.AsText := MailText(FRes);
  Say(_('Đã sao chép báo cáo.'));
end;

procedure TMailPanel.CopyFixClick(Sender: TObject);
var
  f: TMailFinding;
begin
  if (Lv.Selected = nil) or (Lv.Selected.Data = nil) then
    Exit;
  f := FRes.Findings[PtrInt(Lv.Selected.Data) - 1];
  if f.Fix = '' then
  begin
    Say(_('Mục này không cần sửa.'));
    Exit;
  end;
  Clipboard.AsText := f.Fix;
  Say(_('Đã chép cách sửa.'));
end;

end.
