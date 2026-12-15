{ tNetKit – hộp In nhãn (cùng bố cục hộp Xuất báo cáo: tuỳ chọn trái · xem trước phải): nhãn thiết bị (chọn thiết bị,
  dòng in, mã tài sản, QR) hoặc nhãn cáp / cổng patch panel theo ANSI/TIA-606 (vị trí · tủ · patch panel · cổng, hai đầu).
  Lưu trang HTML rồi mở bằng trình duyệt để in. Nhãn không ghi tNetKit là PRO (pfCleanReport). Lõi: tnk_labels. }
unit tnk_labelform;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, tnk_labels;

{ Devs = danh sách thiết bị để chọn; Checked = chọn sẵn (rỗng = chọn hết). Trả về True khi đã lưu; Msg = câu báo. }
function ShowLabelsDialog(AOwner: TComponent; const Devs: TLabelDevs; const Checked: array of Boolean;
  StartKind: TLabelKind; out Msg: string): Boolean;

implementation

uses
  Math, StrUtils, Controls, Graphics, StdCtrls, ExtCtrls, CheckLst, Dialogs, LCLIntf, tnk_ui, tnk_combo, tnk_i18n, tnk_dialogs,
  tnk_model, tnk_qr, tnk_pro, tnk_proform;

type
  TLabelForm = class(TForm)
  private
    FDevs: TLabelDevs;
    FMsg: string;
    CKind, CSheet: TTnkCombo;
    PDev, PCab: TPanel;
    LDevs: TCheckListBox;
    XIp, XMac, XVendor, XLoc, XQr, XBoth, XClean: TCheckBox;
    ETag, ESite, ERack, EPanel, EFrom, ETo: TEdit;
    LCount: TLabel;
    Pb: TPaintBox;
    function Opts: TLabelOpts;
    function SelDevs: TLabelDevs;
    procedure Changed(Sender: TObject);
    procedure PreviewPaint(Sender: TObject);
    procedure GoClick(Sender: TObject);
    procedure CancelClick(Sender: TObject);
    procedure AllClick(Sender: TObject);
  end;

function TLabelForm.Opts: TLabelOpts;
begin
  Result := DefaultLabelOpts;
  Result.Kind := TLabelKind(EnsureRange(CKind.ItemIndex, 0, 1));
  Result.Sheet := TLabelSheet(EnsureRange(CSheet.ItemIndex, 0, 2));
  Result.ShowIp := XIp.Checked;
  Result.ShowMac := XMac.Checked;
  Result.ShowVendor := XVendor.Checked;
  Result.ShowLoc := XLoc.Checked;
  Result.ShowQr := XQr.Checked;
  Result.TagPrefix := Trim(ETag.Text);
  Result.Site := Trim(ESite.Text);
  Result.Rack := Trim(ERack.Text);
  Result.Panel := Trim(EPanel.Text);
  Result.PortFrom := EnsureRange(StrToIntDef(EFrom.Text, 1), 0, 9999);
  Result.PortTo := EnsureRange(StrToIntDef(ETo.Text, Result.PortFrom), Result.PortFrom, Result.PortFrom + 575);
  Result.BothEnds := XBoth.Checked;
  Result.Clean := XClean.Checked and ProAllowed(pfCleanReport);
end;

function TLabelForm.SelDevs: TLabelDevs;
var
  i: Integer;
begin
  Result := nil;
  for i := 0 to LDevs.Count - 1 do
    if LDevs.Checked[i] then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := FDevs[i];
    end;
end;

procedure TLabelForm.Changed(Sender: TObject);
var
  n: Integer;
begin
  if (Sender = XClean) and XClean.Checked and not ProAllowed(pfCleanReport) then
  begin
    XClean.Checked := False;
    ProLockedDlg(pfCleanReport);
  end;
  PDev.Visible := CKind.ItemIndex = 0;
  PCab.Visible := CKind.ItemIndex = 1;
  n := Length(BuildLabels(Opts, SelDevs));
  LCount.Caption := Format(_('%d nhãn'), [n]);
  Pb.Invalidate;
end;

procedure TLabelForm.AllClick(Sender: TObject);
var
  i: Integer;
  v: Boolean;
begin
  v := False;
  for i := 0 to LDevs.Count - 1 do
    if not LDevs.Checked[i] then
      v := True;
  for i := 0 to LDevs.Count - 1 do
    LDevs.Checked[i] := v;
  Changed(nil);
end;

procedure TLabelForm.PreviewPaint(Sender: TObject);
var
  c: TCanvas;
  o: TLabelOpts;
  items: TLabelItems;
  wmm, hmm, k: Double;
  lw, lh, cols, gap, i, j, x, y, qx, qs, tx, ty, mx, my, cell: Integer;
  q: TQrMatrix;
  t: string;
begin
  c := Pb.Canvas;
  c.Brush.Color := HexToColor('#E2E8F0');  {noi18n}
  c.FillRect(0, 0, Pb.Width, Pb.Height);
  o := Opts;
  items := BuildLabels(o, SelDevs);
  if Length(items) = 0 then
  begin
    c.Font.Color := ClrMuted;
    c.TextOut(S(20), S(20), _('Chọn ít nhất một thiết bị.'));
    Exit;
  end;
  SheetSize(o.Sheet, wmm, hmm);
  // phóng to cho dễ xem: 2 nhãn mỗi hàng (nhãn quấn cáp: 3), tối đa 6 px/mm
  gap := S(16);
  cols := IfThen(o.Sheet = lsWrap, 3, 2);
  k := Min(S(60) / 10, (Pb.Width - gap * (cols + 1)) / (cols * wmm));
  lw := Round(wmm * k);
  lh := Round(hmm * k);
  cols := Max(1, (Pb.Width - gap) div (lw + gap));
  for i := 0 to High(items) do
  begin
    x := gap + (i mod cols) * (lw + gap);
    y := gap + (i div cols) * (lh + gap);
    if y > Pb.Height then
      Break;
    c.Brush.Color := clWhite;
    c.Pen.Color := ClrLine;
    c.Rectangle(x, y, x + lw, y + lh);
    qx := x + Round(2.5 * k);
    tx := qx;
    if (items[i].Qr <> '') and (o.Sheet <> lsWrap) then
    begin
      qs := Round((hmm - 6) * k);
      q := QrEncode(items[i].Qr);
      if q.Size > 0 then
      begin
        cell := Max(1, qs div (q.Size + 8));
        mx := qx + (qs - cell * q.Size) div 2;
        my := y + Round(3 * k) + (qs - cell * q.Size) div 2;
        c.Brush.Color := clBlack;
        for ty := 0 to q.Size - 1 do
          for j := 0 to q.Size - 1 do
            if q.Dark[ty][j] then
              c.FillRect(mx + j * cell, my + ty * cell, mx + (j + 1) * cell, my + (ty + 1) * cell);
      end;
      tx := qx + qs + Round(2 * k);
    end;
    c.Brush.Style := bsClear;
    ty := y + Round(3 * k);
    c.Font.Name := UIFontHead;
    c.Font.Style := [fsBold];
    c.Font.Color := clBlack;
    if o.Kind = lkCable then
      c.Font.Height := -Round(4.6 * k)
    else
      c.Font.Height := -Round(3.2 * k);
    t := items[i].Title;
    while (t <> '') and (tx + c.TextWidth(t) > x + lw - S(4)) do
      SetLength(t, Length(t) - 1);
    if o.Sheet = lsWrap then
    begin
      c.TextOut(x + (lw - c.TextWidth(t)) div 2, ty, t);
      Inc(ty, c.TextHeight(t));
      c.TextOut(x + (lw - c.TextWidth(t)) div 2, ty, t);
    end
    else
      c.TextOut(tx, ty, t);
    Inc(ty, c.TextHeight('Ag'));
    c.Font.Name := UIFontBody;
    c.Font.Style := [];
    c.Font.Height := -Round(2.4 * k);
    for j := 0 to High(items[i].Lines) do
    begin
      t := items[i].Lines[j];
      if o.Sheet = lsWrap then
        c.TextOut(x + (lw - c.TextWidth(t)) div 2, ty, t)
      else
        c.TextOut(tx, ty, t);
      Inc(ty, c.TextHeight('Ag'));
    end;
    if items[i].Tag <> '' then
    begin
      c.Font.Name := UIFontHead;
      c.Font.Style := [fsBold];
      c.Font.Height := -Round(2.8 * k);
      c.TextOut(tx, ty + S(2), items[i].Tag);
    end;
    if not o.Clean then
    begin
      c.Font.Name := UIFontBody;
      c.Font.Style := [];
      c.Font.Height := -Max(8, Round(1.8 * k));
      c.Font.Color := HexToColor('#94A3B8');  {noi18n}
      c.TextOut(x + lw - c.TextWidth('tNetKit') - S(4), y + lh - c.TextHeight('t') - S(1), 'tNetKit');  {noi18n}
    end;
    c.Brush.Style := bsSolid;
  end;
end;

procedure TLabelForm.GoClick(Sender: TObject);
var
  dlg: TSaveDialog;
  o: TLabelOpts;
  items: TLabelItems;
begin
  o := Opts;
  items := BuildLabels(o, SelDevs);
  if Length(items) = 0 then
    Exit;
  dlg := TSaveDialog.Create(Self);
  try
    dlg.Options := dlg.Options + [ofOverwritePrompt];
    dlg.Filter := 'HTML (*.html)|*.html';  {noi18n}
    dlg.DefaultExt := 'html';  {noi18n}
    dlg.FileName := IfThen(o.Kind = lkCable, _('nhan-cap'), _('nhan-thiet-bi')) + '-' + FormatDateTime('yyyymmdd', Now) + '.html';  {noi18n}
    if not dlg.Execute then
      Exit;
    WriteText(dlg.FileName, LabelsHtml(o, items));
    AuditLog('labels', Format('%d -> %s', [Length(items), ExtractFileName(dlg.FileName)]));  {noi18n}
    OpenDocument(dlg.FileName);
    FMsg := Format(_('Đã lưu %d nhãn: %s – in từ trình duyệt.'), [Length(items), dlg.FileName]);
    ModalResult := mrOk;
  finally
    dlg.Free;
  end;
end;

procedure TLabelForm.CancelClick(Sender: TObject);
begin
  ModalResult := mrCancel;
end;

function ShowLabelsDialog(AOwner: TComponent; const Devs: TLabelDevs; const Checked: array of Boolean;
  StartKind: TLabelKind; out Msg: string): Boolean;
var
  f: TLabelForm;
  hd: TTnkHeader;
  ft, left, ln: TPanel;
  sb: TScrollBox;
  b: TTnkButton;
  w, h, lw, x, y, cw, i: Integer;
  par: TWinControl;
  s_: TLabelSheet;

  procedure Lbl(const T: string; Bold: Boolean = False);
  begin
    with TLabel.Create(f) do
    begin
      Parent := par;
      ShowAccelChar := False;
      Caption := T;
      if Bold then
      begin
        Font.Name := UIFontHead;
        Font.Style := [fsBold];
        Font.Color := ClrInk;
      end
      else
        Font.Color := ClrText;
      SetBounds(x, y, cw, S(20));
    end;
    Inc(y, S(24));
  end;

  function Ed(const V, Hint_: string; X_, W_: Integer; Adv: Boolean = True): TEdit;
  begin
    Result := TEdit.Create(f);
    Result.Parent := par;
    Result.SetBounds(X_, y, W_, S(28));
    Result.Text := V;
    Result.TextHint := Hint_;
    Result.OnChange := @f.Changed;
    if Adv then
      Inc(y, S(38));
  end;

  function Cb(const T: string; Checked_: Boolean): TCheckBox;
  begin
    Result := TCheckBox.Create(f);
    Result.Parent := par;
    Result.Caption := StringReplace(T, '&', '&&', [rfReplaceAll]);
    Result.Checked := Checked_;
    Result.SetBounds(x, y, cw, S(24));
    Result.OnChange := @f.Changed;
    Inc(y, S(28));
  end;

  function Sec: TPanel;
  begin
    Result := TPanel.Create(f);
    Result.Parent := sb;
    Result.BevelOuter := bvNone;
    Result.Color := clWhite;
    Result.ParentColor := False;
  end;

begin
  Msg := '';
  f := TLabelForm.CreateNew(AOwner, 1);
  try
    f.FDevs := Devs;
    f.Caption := _('In nhãn');
    f.BorderStyle := bsSizeable;
    f.BorderIcons := [biSystemMenu, biMaximize];
    f.Position := poOwnerFormCenter;
    f.Font.Name := UIFontBody;
    f.Font.Size := FS(9);
    f.Color := clWhite;
    w := Min(S(1120), Screen.WorkAreaWidth * 92 div 100);
    h := Min(S(800), Screen.WorkAreaHeight * 85 div 100);
    f.SetBounds(0, 0, w, h);
    f.Constraints.MinWidth := Min(w, S(820));
    f.Constraints.MinHeight := Min(h, S(480));

    hd := TTnkHeader.Create(f);
    hd.Parent := f;
    hd.Align := alTop;
    hd.Height := S(60);
    hd.SubTitle := _('In nhãn');

    ft := MakeFooter(f, w);
    b := TTnkButton.Create(f);
    b.Parent := ft;
    b.Caption := _('Hủy');
    b.Kind := bkLight;
    b.Height := S(36);
    b.FitWidth;
    b.SetBounds(S(24), S(12), b.Width, S(36));
    b.OnClick := @f.CancelClick;
    f.LCount := TLabel.Create(f);
    f.LCount.Parent := ft;
    f.LCount.Font.Color := ClrMuted;
    f.LCount.SetBounds(b.Left + b.Width + S(16), S(22), S(200), S(20));
    b := TTnkButton.Create(f);
    b.Parent := ft;
    b.Kind := bkPrimary;
    b.Upper := True;
    b.Icon := 'printer';
    b.Caption := _('Lưu & in');
    b.Height := S(36);
    b.FitWidth;
    b.SetBounds(w - S(24) - Max(S(150), b.Width), S(12), Max(S(150), b.Width), S(36));
    b.Tag := 1;
    b.OnClick := @f.GoClick;

    lw := S(340);
    left := TPanel.Create(f);
    left.Parent := f;
    left.Align := alLeft;
    left.Width := lw;
    left.BevelOuter := bvNone;
    left.Color := clWhite;
    left.ParentColor := False;
    ln := TPanel.Create(f);
    ln.Parent := f;
    ln.Align := alLeft;
    ln.Left := lw + 1;
    ln.Width := 1;
    ln.BevelOuter := bvNone;
    ln.Color := ClrLine;
    ln.ParentColor := False;
    sb := TScrollBox.Create(f);
    sb.Parent := left;
    sb.Align := alClient;
    sb.BorderStyle := bsNone;
    sb.Color := clWhite;
    sb.HorzScrollBar.Visible := False;
    sb.VertScrollBar.Tracking := True;
    sb.VertScrollBar.Increment := S(24);
    f.Pb := TPaintBox.Create(f);
    f.Pb.Parent := f;
    f.Pb.Align := alClient;
    f.Pb.OnPaint := @f.PreviewPaint;

    par := sb;
    x := S(20);
    cw := lw - S(44);
    y := S(16);
    Lbl(_('Loại nhãn'), True);
    f.CKind := TTnkCombo.Create(f);
    f.CKind.Parent := sb;
    f.CKind.Style := csDropDownList;
    f.CKind.Items.Add(_('Nhãn thiết bị'));
    f.CKind.Items.Add(_('Nhãn cáp & cổng (TIA-606)'));
    f.CKind.ItemIndex := Ord(StartKind);
    f.CKind.SetBounds(x, y, cw, S(30));
    f.CKind.OnChange := @f.Changed;
    Inc(y, S(40));
    Lbl(_('Khổ nhãn'), True);
    f.CSheet := TTnkCombo.Create(f);
    f.CSheet.Parent := sb;
    f.CSheet.Style := csDropDownList;
    for s_ := Low(TLabelSheet) to High(TLabelSheet) do
      f.CSheet.Items.Add(SheetName(s_));
    f.CSheet.ItemIndex := IfThen(StartKind = lkCable, 2, 0);
    f.CSheet.SetBounds(x, y, cw, S(30));
    f.CSheet.OnChange := @f.Changed;
    Inc(y, S(44));

    { phần thiết bị }
    f.PDev := Sec;
    f.PDev.SetBounds(0, y, lw - S(20), S(470));
    par := f.PDev;
    y := 0;
    Lbl(_('Thiết bị'), True);
    f.LDevs := TCheckListBox.Create(f);
    f.LDevs.Parent := f.PDev;
    f.LDevs.SetBounds(x, y, cw, S(150));
    for i := 0 to High(Devs) do
    begin
      f.LDevs.Items.Add(Devs[i].Name + '  ·  ' + Devs[i].Ip);
      f.LDevs.Checked[i] := (Length(Checked) = 0) or ((i <= High(Checked)) and Checked[i]);
    end;
    f.LDevs.OnClickCheck := @f.Changed;
    Inc(y, S(156));
    b := TTnkButton.Create(f);
    b.Parent := f.PDev;
    b.Kind := bkLight;
    b.Caption := _('Chọn hết / bỏ chọn');
    b.Height := S(28);
    b.FitWidth;
    b.SetBounds(x, y, b.Width, S(28));
    b.OnClick := @f.AllClick;
    Inc(y, S(38));
    Lbl(_('In trên nhãn'), True);
    f.XIp := Cb(_('Địa chỉ IP'), True);
    f.XMac := Cb('MAC', True);  {noi18n}
    f.XVendor := Cb(_('Nhà sản xuất'), False);
    f.XLoc := Cb(_('Cổng switch (đã đọc ở Switch & cổng)'), True);
    Lbl(_('Mã tài sản (asset tag)'));
    f.ETag := Ed('', _('Tiền tố, VD TS- → TS-0001…'), x, cw);

    { phần cáp }
    y := f.PDev.Top;
    f.PCab := Sec;
    f.PCab.SetBounds(0, y, lw - S(20), S(330));
    par := f.PCab;
    y := 0;
    Lbl(_('Mã cáp (TIA-606)'), True);
    Lbl(_('Vị trí (tầng / phòng, không bắt buộc)'));
    f.ESite := Ed('', _('VD T2'), x, cw);
    Lbl(_('Tủ rack · patch panel'));
    f.ERack := Ed('R1', _('Tủ'), x, (cw - S(10)) div 2, False);  {noi18n}
    f.EPanel := Ed('PP1', _('Patch panel'), x + (cw + S(10)) div 2, (cw - S(10)) div 2);  {noi18n}
    Lbl(_('Cổng từ · đến'));
    f.EFrom := Ed('1', '', x, (cw - S(10)) div 2, False);  {noi18n}
    f.ETo := Ed('24', '', x + (cw + S(10)) div 2, (cw - S(10)) div 2);  {noi18n}
    f.XBoth := Cb(_('In 2 nhãn mỗi cáp (đầu A + đầu B)'), True);
    with TLabel.Create(f) do
    begin
      Parent := f.PCab;
      ShowAccelChar := False;
      WordWrap := True;
      AutoSize := False;
      Font.Color := ClrMuted;
      Font.Size := FS(8);
      Caption := _('Mã = vị trí – tủ – patch panel – cổng. Cùng một mã ở hai đầu cáp và trên cổng patch panel – tra ngược được từ ổ mạng về tủ.');
      SetBounds(x, y, cw, S(54));
    end;

    { chung }
    par := sb;
    y := f.PDev.Top + f.PDev.Height + S(6);
    f.XQr := Cb(_('Mã QR'), True);
    f.XClean := Cb(_('Không ghi tNetKit trên nhãn') + ProSuffix, ProClean(Store.Settings.ReportClean));

    f.Changed(nil);
    f.ActiveControl := f.CKind;
    Result := f.ShowModal = mrOk;
    if Result then
      Msg := f.FMsg;
  finally
    f.Free;
  end;
end;

end.
