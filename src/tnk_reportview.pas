{ tNetKit – khung xem trước báo cáo: chia tài liệu (tnk_report) thành trang A4, xếp dọc như trình đọc PDF;
  phóng to / thu nhỏ, "Vừa khung", số trang đang xem. Bố cục tính theo milimét nên xem trước khớp với bản in
  của trang HTML (@page A4, lề 12 mm). Chế độ chữ (CSV / JSON / tóm tắt AI): các dòng chữ đều chia trang. }
unit tnk_reportview;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Controls, Graphics, Forms, ExtCtrls, StdCtrls, tnk_report, tnk_netmap, tnk_combo;

type
  TItemKind = (ikHeader, ikKpis, ikHeading, ikPara, ikTHead, ikRow, ikMap, ikText);

  TPlaced = record
    Kind: TItemKind;
    Page: Integer;
    Y, H: Double;              // mm
    Block, Row: Integer;
    Lines: array of array of string;   // ô → các dòng (chính)
    Subs: array of array of string;    // ô → các dòng phụ
    Text: array of string;             // đoạn chữ / dòng chữ đều
  end;

  { TReportPreview }

  TReportPreview = class(TPanel)
  private
    FBar: TPanel;
    FLbl: TLabel;
    FZoom: TTnkCombo;
    FBox: TScrollBox;
    FPaint: TPaintBox;
    FDoc: TReportDoc;
    FHasDoc: Boolean;
    FTextLines: TStringList;
    FItems: array of TPlaced;
    FPages: Integer;
    FMaps: array of TNetMap;   // theo khối
    FMeasure: TBitmap;
    FMsg: string;
    procedure ClearMaps;
    procedure Layout;
    procedure Relayout;
    function Scale: Double;
    function PageTop(I: Integer): Integer;
    function PageLeft: Integer;
    procedure PaintPages(Sender: TObject);
    procedure ZoomChange(Sender: TObject);
    procedure BoxResize(Sender: TObject);
    procedure UpdateLabel;
    procedure DrawPage(Cv: TCanvas; P, X0, Y0: Integer; K: Double);
    function Wrap(const S: string; WidthMm: Double; Pt: Double; const FontName: string; Bold: Boolean): TStringArray;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure SetDoc(const D: TReportDoc);
    procedure SetText(const Title, S: string);
    procedure SetMessage(const S: string);
    property Pages: Integer read FPages;
  end;

{ vẽ sơ đồ thu gọn vừa khung (X, Y, W, H) – xem trước báo cáo, ảnh mẫu sơ đồ }
procedure DrawMapThumb(Cv: TCanvas; M: TNetMap; X, Y, W, H: Integer);

implementation

uses
  Math, StrUtils, LCLIntf, LCLType, tnk_ui, tnk_i18n, tnk_brand;

const
  PW = 210.0;
  PH = 297.0;
  MG = 12.0;                // lề
  CW = PW - 2 * MG;         // bề rộng nội dung
  BOTTOM = PH - MG - 6;     // chừa chỗ chân trang
  PT_MM = 0.352778;
  MK = 8.0;                 // px / mm khi đo chữ
  PT_BODY = 8.0;
  PT_SMALL = 6.8;
  PT_HEAD = 7.2;
  PT_H2 = 11.5;
  PT_MONO = 7.0;
  PAD = 1.6;                // đệm ô (mm)
  GAP = 14;                 // khoảng giữa trang (px)

function MonoFont: string;
begin
  {$IFDEF WINDOWS}
  Result := 'Consolas';   {noi18n}
  {$ELSE}
  Result := 'DejaVu Sans Mono';   {noi18n}
  {$ENDIF}
end;

function LineH(Pt: Double): Double;
begin
  Result := Pt * PT_MM * 1.38;
end;

function StColor(St: Integer): TColor;
begin
  case St of
    RS_WARN: Result := HexToColor('#D97706');
    RS_DANGER: Result := HexToColor('#DC2626');
    RS_MY, RS_OK: Result := HexToColor('#3E8C66');
    RS_MUTED: Result := HexToColor('#64748B');
    RS_BOLD: Result := HexToColor('#0F172A');
  else
    Result := HexToColor('#334155');
  end;
end;

function SevColor(St: Integer): TColor;
begin
  case St - RS_SEV of
    3: Result := HexToColor('#DC2626');
    2: Result := HexToColor('#D97706');
    1: Result := HexToColor('#2563EB');
  else
    Result := HexToColor('#64748B');
  end;
end;

{ TReportPreview }

constructor TReportPreview.Create(AOwner: TComponent);
var
  i: Integer;
begin
  inherited Create(AOwner);
  BevelOuter := bvNone;
  Color := HexToColor('#E2E8F0');
  ParentColor := False;
  FTextLines := TStringList.Create;
  FMeasure := TBitmap.Create;
  FMeasure.SetSize(8, 8);
  FBar := TPanel.Create(Self);
  FBar.Parent := Self;
  FBar.Align := alTop;
  FBar.Height := S(44);
  FBar.BevelOuter := bvNone;
  FBar.Color := ClrSoft;
  FBar.ParentColor := False;
  FLbl := TLabel.Create(Self);
  FLbl.Parent := FBar;
  FLbl.ShowAccelChar := False;
  FLbl.Font.Name := UIFontHead;
  FLbl.Font.Style := [fsBold];
  FLbl.Font.Color := ClrInk;
  FLbl.Caption := _('Xem trước');
  FLbl.SetBounds(S(14), S(12), S(260), S(22));
  FZoom := TTnkCombo.Create(Self);
  FZoom.Parent := FBar;
  FZoom.Style := csDropDownList;
  FZoom.Items.Add(_('Vừa khung'));
  for i in [50, 75, 100, 125, 150] do
    FZoom.Items.Add(IntToStr(i) + '%');
  FZoom.ItemIndex := 0;
  FZoom.Width := S(130);
  FZoom.Anchors := [akTop, akRight];
  FZoom.OnChange := @ZoomChange;
  FBox := TScrollBox.Create(Self);
  FBox.Parent := Self;
  FBox.Align := alClient;
  FBox.BorderStyle := bsNone;
  FBox.Color := HexToColor('#E2E8F0');
  FBox.VertScrollBar.Tracking := True;
  FBox.VertScrollBar.Increment := S(40);
  FBox.OnResize := @BoxResize;
  FPaint := TPaintBox.Create(Self);
  FPaint.Parent := FBox;
  FPaint.OnPaint := @PaintPages;
end;

destructor TReportPreview.Destroy;
begin
  ClearMaps;
  FTextLines.Free;
  FMeasure.Free;
  inherited Destroy;
end;

procedure TReportPreview.ClearMaps;
var
  i: Integer;
begin
  for i := 0 to High(FMaps) do
    FMaps[i].Free;
  FMaps := nil;
end;

procedure TReportPreview.SetDoc(const D: TReportDoc);
var
  i: Integer;
  err: string;
begin
  ClearMaps;
  FDoc := D;
  { hình SVG dựng sẵn (biểu đồ, lưới IP…) chỉ có trong tệp HTML – xem trước ghi một dòng thay thế }
  for i := 0 to High(FDoc.Blocks) do
    if FDoc.Blocks[i].Kind = rbSvg then
    begin
      FDoc.Blocks[i].Kind := rbPara;
      FDoc.Blocks[i].St := RS_MUTED;
      FDoc.Blocks[i].Text := _('(Hình minh hoạ – có trong tệp HTML khi xuất.)');
    end;
  FHasDoc := True;
  FMsg := '';
  FTextLines.Clear;
  SetLength(FMaps, Length(D.Blocks));
  for i := 0 to High(D.Blocks) do
    if D.Blocks[i].Kind = rbMap then
    begin
      FMaps[i] := TNetMap.Create;
      if not FMaps[i].FromJson(D.Blocks[i].MapJson, err) then
        FreeAndNil(FMaps[i]);
    end;
  Layout;
  Relayout;
end;

procedure TReportPreview.SetText(const Title, S: string);
begin
  ClearMaps;
  FHasDoc := False;
  FMsg := '';
  FDoc := Default(TReportDoc);
  FDoc.Title := Title;
  FTextLines.Text := S;
  Layout;
  Relayout;
end;

procedure TReportPreview.SetMessage(const S: string);
begin
  ClearMaps;
  FHasDoc := False;
  FTextLines.Clear;
  FItems := nil;
  FPages := 0;
  FMsg := S;
  Relayout;
end;

function TReportPreview.Wrap(const S: string; WidthMm: Double; Pt: Double; const FontName: string;
  Bold: Boolean): TStringArray;
var
  cv: TCanvas;
  words: TStringArray;
  cur, w: string;
  i, maxPx: Integer;

  procedure Push(const L: string);
  begin
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := L;
  end;

begin
  Result := nil;
  if S = '' then
    Exit;
  cv := FMeasure.Canvas;
  cv.Font.Name := FontName;
  cv.Font.Height := -Round(Pt * PT_MM * MK);
  cv.Font.Style := [];
  if Bold then
    cv.Font.Style := [fsBold];
  maxPx := Max(8, Round(WidthMm * MK));
  words := S.Split([' ']);
  cur := '';
  for i := 0 to High(words) do
  begin
    w := words[i];
    if cur = '' then
      cur := w
    else if cv.TextWidth(cur + ' ' + w) <= maxPx then
      cur := cur + ' ' + w
    else
    begin
      Push(cur);
      cur := w;
    end;
    // từ quá dài: cắt theo ký tự (UTF-8 an toàn: cắt ở đầu byte ký tự)
    while cv.TextWidth(cur) > maxPx do
    begin
      w := cur;
      while (Length(w) > 1) and (cv.TextWidth(w) > maxPx) do
      begin
        Delete(w, Length(w), 1);
        while (Length(w) > 1) and (Ord(w[Length(w)]) and $C0 = $80) do
          Delete(w, Length(w), 1);
        if (Length(w) > 0) and (Ord(w[Length(w)]) >= $C0) then
          Delete(w, Length(w), 1);
      end;
      if w = '' then
        Break;
      Push(w);
      cur := Copy(cur, Length(w) + 1, MaxInt);
    end;
  end;
  if cur <> '' then
    Push(cur);
end;

procedure TReportPreview.Layout;
var
  y, h, lh, slh, tot: Double;
  page, bi, r, c, n: Integer;
  b: TRBlock;
  it, hd: TPlaced;
  colMm: array of Double;
  x1, y1, x2, y2: Double;

  procedure NewPage;
  begin
    Inc(page);
    y := MG;
  end;

  procedure Put(var P: TPlaced);
  begin
    P.Page := page;
    P.Y := y;
    SetLength(FItems, Length(FItems) + 1);
    FItems[High(FItems)] := P;
    y := y + P.H;
  end;

  function HeadItem: TPlaced;
  var
    cc: Integer;
    mx: Integer;
  begin
    Result := Default(TPlaced);
    Result.Kind := ikTHead;
    Result.Block := bi;
    SetLength(Result.Lines, Length(b.Head));
    mx := 1;
    for cc := 0 to High(b.Head) do
    begin
      Result.Lines[cc] := Wrap(b.Head[cc], colMm[cc] - 2 * PAD, PT_HEAD, UIFontHead, True);
      mx := Max(mx, Length(Result.Lines[cc]));
    end;
    Result.H := mx * LineH(PT_HEAD) + 2 * PAD;
  end;

begin
  FItems := nil;
  colMm := nil;
  page := 0;
  y := MG;
  if FHasDoc then
  begin
    it := Default(TPlaced);
    it.Kind := ikHeader;
    it.H := 30;
    it.Page := 0;
    it.Y := 0;
    SetLength(FItems, 1);
    FItems[0] := it;
    y := 36;
    for bi := 0 to High(FDoc.Blocks) do
    begin
      b := FDoc.Blocks[bi];
      it := Default(TPlaced);
      it.Block := bi;
      case b.Kind of
        rbHeading:
          begin
            it.Kind := ikHeading;
            it.H := LineH(PT_H2) + 4;
            if y + it.H + 16 > BOTTOM then
              NewPage;
            Put(it);
          end;
        rbPara:
          begin
            it.Kind := ikPara;
            it.Text := Wrap(b.Text, CW, PT_SMALL, UIFontBody, False);
            it.H := Length(it.Text) * LineH(PT_SMALL) + 3;
            if y + it.H > BOTTOM then
              NewPage;
            Put(it);
          end;
        rbKpis:
          begin
            it.Kind := ikKpis;
            it.H := 19;
            if y + it.H > BOTTOM then
              NewPage;
            Put(it);
          end;
        rbTable:
          begin
            tot := 0;
            for c := 0 to High(b.ColW) do
              tot := tot + b.ColW[c];
            SetLength(colMm, Length(b.ColW));
            for c := 0 to High(b.ColW) do
              colMm[c] := CW * b.ColW[c] / Max(1.0, tot);
            it := HeadItem;
            if y + it.H + 10 > BOTTOM then
              NewPage;
            Put(it);
            lh := LineH(PT_BODY);
            slh := LineH(PT_SMALL);
            for r := 0 to High(b.Rows) do
            begin
              it := Default(TPlaced);
              it.Kind := ikRow;
              it.Block := bi;
              it.Row := r;
              SetLength(it.Lines, Length(b.Rows[r]));
              SetLength(it.Subs, Length(b.Rows[r]));
              h := lh;
              for c := 0 to Min(High(b.Rows[r]), High(colMm)) do
              begin
                if b.Rows[r][c].St = RS_MONO then
                  it.Lines[c] := Wrap(b.Rows[r][c].T, colMm[c] - 2 * PAD, PT_MONO, MonoFont, False)
                else if b.Rows[r][c].St >= RS_SEV then
                begin
                  SetLength(it.Lines[c], 1);
                  it.Lines[c][0] := b.Rows[r][c].T;
                end
                else
                  it.Lines[c] := Wrap(b.Rows[r][c].T, colMm[c] - 2 * PAD, PT_BODY, UIFontBody,
                    b.Rows[r][c].St in [RS_BOLD, RS_MY]);
                it.Subs[c] := Wrap(b.Rows[r][c].Sub, colMm[c] - 2 * PAD, PT_SMALL, UIFontBody, False);
                n := Max(1, Length(it.Lines[c]));
                h := Max(h, n * lh + Length(it.Subs[c]) * slh);
              end;
              it.H := h + 2 * PAD;
              if y + it.H > BOTTOM then
              begin
                NewPage;
                hd := HeadItem;
                Put(hd);
              end;
              Put(it);
            end;
            y := y + 3;
          end;
        rbMap:
          begin
            it.Kind := ikMap;
            if (bi <= High(FMaps)) and (FMaps[bi] <> nil) and (FMaps[bi].Count > 0) then
            begin
              FMaps[bi].Bounds(x1, y1, x2, y2);
              // như SVG trong HTML: 1 đơn vị sơ đồ = 1 px (96 dpi = 0,2646 mm), không phóng to quá khung
              it.H := Min(170.0, Min(CW - 4, (x2 - x1 + 40) * 0.2646) * Max(1.0, y2 - y1 + 40) / Max(1.0, x2 - x1 + 40)) + 5;
            end
            else
              it.H := 12;
            if y + it.H > BOTTOM then
              NewPage;
            Put(it);
          end;
      end;
    end;
  end
  else if FTextLines.Count > 0 then
  begin
    lh := LineH(PT_MONO);
    for r := 0 to FTextLines.Count - 1 do
    begin
      it := Default(TPlaced);
      it.Kind := ikText;
      it.Text := Wrap(StringReplace(FTextLines[r], #9, '    ', [rfReplaceAll]), CW, PT_MONO, MonoFont, False);  {noi18n}
      if Length(it.Text) = 0 then
      begin
        SetLength(it.Text, 1);
        it.Text[0] := '';
      end;
      it.H := Length(it.Text) * lh;
      if y + it.H > BOTTOM then
        NewPage;
      Put(it);
    end;
  end;
  FPages := IfThen(Length(FItems) > 0, page + 1, 0);
end;

function TReportPreview.Scale: Double;
begin
  if FZoom.ItemIndex <= 0 then
    Result := Max(1.0, (FBox.ClientWidth - S(48)) / PW)
  else
    Result := StrToIntDef(StringReplace(FZoom.Text, '%', '', []), 100) / 100 * Screen.PixelsPerInch / 25.4;
end;

function TReportPreview.PageLeft: Integer;
begin
  Result := Max(S(16), (FPaint.Width - Round(PW * Scale)) div 2);
end;

function TReportPreview.PageTop(I: Integer): Integer;
begin
  Result := S(GAP) + I * (Round(PH * Scale) + S(GAP));
end;

procedure TReportPreview.Relayout;
var
  k: Double;
begin
  k := Scale;
  FPaint.SetBounds(0, 0, Max(FBox.ClientWidth, Round(PW * k) + S(32)),
    Max(FBox.ClientHeight, PageTop(Max(1, FPages)) + S(GAP)));
  FZoom.Left := FBar.ClientWidth - FZoom.Width - S(12);
  FZoom.Top := (FBar.Height - FZoom.Height) div 2;
  UpdateLabel;
  FPaint.Invalidate;
end;

procedure TReportPreview.UpdateLabel;
begin
  if FPages > 0 then
    FLbl.Caption := Format(_('Xem trước · %d trang A4'), [FPages])
  else
    FLbl.Caption := _('Xem trước');
end;

procedure TReportPreview.ZoomChange(Sender: TObject);
begin
  Relayout;
end;

procedure TReportPreview.BoxResize(Sender: TObject);
begin
  Relayout;
end;

procedure DrawMapThumb(Cv: TCanvas; M: TNetMap; X, Y, W, H: Integer);
var
  x1, y1, x2, y2, k, ox, oy: Double;
  i, nx, ny, nw, nh, ic: Integer;
  a, bn: TMapNode;
  r: TRect;
  col: TColor;

  function PX(V: Double): Integer;
  begin
    Result := X + Round(ox + (V - x1) * k);
  end;

  function PY(V: Double): Integer;
  begin
    Result := Y + Round(oy + (V - y1) * k);
  end;

begin
  M.Bounds(x1, y1, x2, y2);
  x1 := x1 - 20; y1 := y1 - 20; x2 := x2 + 20; y2 := y2 + 20;
  k := Min(W / Max(1.0, x2 - x1), H / Max(1.0, y2 - y1));
  ox := (W - (x2 - x1) * k) / 2;
  oy := (H - (y2 - y1) * k) / 2;
  for i := 0 to High(M.Links) do
  begin
    a := M.Find(M.Links[i].A);
    bn := M.Find(M.Links[i].B);
    if (a = nil) or (bn = nil) then
      Continue;
    Cv.Pen.Width := Max(1, Round(k * 2));
    Cv.Pen.Style := psSolid;
    if M.Links[i].Kind = 'wifi' then
    begin
      Cv.Pen.Color := HexToColor('#8B5CF6');
      Cv.Pen.Style := psDash;
      Cv.Pen.Width := 1;
    end
    else if M.Links[i].Kind = 'wan' then
      Cv.Pen.Color := HexToColor('#F59E0B')
    else if M.Links[i].Kind = 'vpn' then
    begin
      Cv.Pen.Color := HexToColor('#10B981');
      Cv.Pen.Style := psDot;
      Cv.Pen.Width := 1;
    end
    else
      Cv.Pen.Color := HexToColor('#94A3B8');
    Cv.Line(PX(a.X), PY(a.Y), PX(bn.X), PY(bn.Y));
  end;
  Cv.Pen.Style := psSolid;
  nw := Max(6, Round(NODE_W * k));
  nh := Max(4, Round(NODE_H * k));
  for i := 0 to M.Count - 1 do
  begin
    a := M[i];
    nx := PX(a.X) - nw div 2;
    ny := PY(a.Y) - nh div 2;
    col := HexToColor(TypeColor(a.Typ));
    Cv.Pen.Color := col;
    Cv.Pen.Width := 1;
    if a.State = 2 then
      Cv.Brush.Color := HexToColor('#FFF1F2')
    else
      Cv.Brush.Color := clWhite;
    Cv.RoundRect(nx, ny, nx + nw, ny + nh, Max(2, nh div 5), Max(2, nh div 5));
    ic := nh - Max(2, nh div 4);
    Cv.Brush.Color := col;
    Cv.Pen.Color := col;
    Cv.RoundRect(nx + (nh - ic) div 2, ny + (nh - ic) div 2, nx + (nh - ic) div 2 + ic, ny + (nh - ic) div 2 + ic, 3, 3);
    if ic >= 20 then
      DrawIcon(Cv, TypeIcon(a.Typ), 'W', nx + (nh - ic) div 2 + (ic - IfThen(ic >= 30, 20, 16)) div 2,
        ny + (nh - ic) div 2 + (ic - IfThen(ic >= 30, 20, 16)) div 2, IfThen(ic >= 30, 20, 16));
    if nh >= 14 then
    begin
      Cv.Brush.Style := bsClear;
      r := Rect(nx + nh + 2, ny + 1, nx + nw - 3, ny + nh - 1);
      Cv.Font.Name := UIFontHead;
      Cv.Font.Style := [fsBold];
      Cv.Font.Color := HexToColor('#0F172A');
      Cv.Font.Height := -Max(6, nh * 30 div 100);
      Cv.TextRect(r, r.Left, ny + nh div 2 - Cv.TextHeight('Ag') + 1, a.Lbl);
      Cv.Font.Style := [];
      Cv.Font.Name := UIFontBody;
      Cv.Font.Color := HexToColor('#64748B');
      Cv.Font.Height := -Max(5, nh * 24 div 100);
      Cv.TextRect(r, r.Left, ny + nh div 2 + 1, IfThen(a.Ip <> '', a.Ip, TypeName(a.Typ)));
      Cv.Brush.Style := bsSolid;
    end;
  end;
end;

procedure TReportPreview.DrawPage(Cv: TCanvas; P, X0, Y0: Integer; K: Double);
var
  i, c, l, xx, yy, cx: Integer;
  it: TPlaced;
  b: TRBlock;
  tot, colX, wmm: Double;
  r: TRect;
  meta, ft: string;

  function MX(V: Double): Integer;
  begin
    Result := X0 + Round(V * K);
  end;

  function MY(V: Double): Integer;
  begin
    Result := Y0 + Round(V * K);
  end;

  procedure SetF(const N: string; Pt: Double; Bold: Boolean; Col: TColor);
  begin
    Cv.Font.Name := N;
    Cv.Font.Height := -Max(1, Round(Pt * PT_MM * K));
    if Bold then
      Cv.Font.Style := [fsBold]
    else
      Cv.Font.Style := [];
    Cv.Font.Color := Col;
  end;

begin
  Cv.Brush.Style := bsClear;
  for i := 0 to High(FItems) do
  begin
    it := FItems[i];
    if it.Page <> P then
      Continue;
    case it.Kind of
      ikHeader:
        begin
          Cv.Brush.Style := bsSolid;
          Cv.Brush.Color := HexToColor('#0F172A');
          Cv.Pen.Color := Cv.Brush.Color;
          Cv.Rectangle(X0, Y0, MX(PW), MY(it.H));
          Cv.Brush.Style := bsClear;
          if FDoc.Clean then
          begin
            // báo cáo sạch: đơn vị thay cho tên app
            SetF(UIFontHead, 10, True, clWhite);
            if FDoc.Org <> '' then
              Cv.TextOut(MX(MG), MY(5), FDoc.Org);
          end
          else
          begin
            SetF(UIFontHead, 10, True, HexToColor('#FDE047'));
            Cv.TextOut(MX(MG), MY(5), 't');
            xx := MX(MG) + Cv.TextWidth('t');
            Cv.Font.Color := HexToColor('#3d9bff');
            Cv.TextOut(xx, MY(5), AppNameRest);
          end;
          SetF(UIFontHead, 15, True, clWhite);
          Cv.TextOut(MX(MG), MY(11), FDoc.Title);
          meta := FDoc.Target + ' · ' + FormatDateTime('dd"/"mm"/"yyyy hh:nn', FDoc.When);
          if (FDoc.Org <> '') and not FDoc.Clean then   // báo cáo sạch: đơn vị đã ở dòng đầu
            meta := FDoc.Org + ' · ' + meta;
          if FDoc.Author <> '' then
            meta := meta + ' · ' + _('Người lập') + ': ' + FDoc.Author;
          SetF(UIFontBody, 7.5, False, HexToColor('#94A3B8'));
          Cv.TextOut(MX(MG), MY(21.5), meta);
        end;
      ikHeading:
        begin
          SetF(UIFontHead, PT_H2, True, HexToColor('#0F172A'));
          Cv.TextOut(MX(MG), MY(it.Y + 2), FDoc.Blocks[it.Block].Text);
        end;
      ikPara:
        begin
          SetF(UIFontBody, PT_SMALL, False, StColor(IfThen(FDoc.Blocks[it.Block].St = RS_NORMAL, RS_MUTED,
            FDoc.Blocks[it.Block].St)));
          for l := 0 to High(it.Text) do
            Cv.TextOut(MX(MG), MY(it.Y + 1 + l * LineH(PT_SMALL)), it.Text[l]);
        end;
      ikText:
        begin
          SetF(MonoFont, PT_MONO, False, HexToColor('#334155'));
          for l := 0 to High(it.Text) do
            Cv.TextOut(MX(MG), MY(it.Y + l * LineH(PT_MONO)), it.Text[l]);
        end;
      ikKpis:
        begin
          b := FDoc.Blocks[it.Block];
          wmm := Min(44.0, (CW - (Length(b.Kpis) - 1) * 3) / Max(1, Length(b.Kpis)));
          for c := 0 to High(b.Kpis) do
          begin
            xx := MX(MG + c * (wmm + 3));
            Cv.Brush.Style := bsSolid;
            Cv.Brush.Color := clWhite;
            Cv.Pen.Color := HexToColor('#E2E8F0');
            Cv.RoundRect(xx, MY(it.Y), xx + Round(wmm * K), MY(it.Y + 16), Round(3 * K), Round(3 * K));
            Cv.Brush.Style := bsClear;
            if b.Kpis[c].St >= RS_SEV then
              SetF(UIFontHead, 15, True, HexToColor('#0F172A'))
            else
              SetF(UIFontHead, 15, True, IfThen(b.Kpis[c].St = RS_NORMAL, HexToColor('#0F172A'), StColor(b.Kpis[c].St)));
            Cv.TextOut(xx + Round(3 * K), MY(it.Y + 1.5), b.Kpis[c].Value);
            if b.Kpis[c].St >= RS_SEV then
            begin
              SetF(UIFontHead, 6.5, True, clWhite);
              Cv.Brush.Style := bsSolid;
              Cv.Brush.Color := SevColor(b.Kpis[c].St);
              Cv.Pen.Color := Cv.Brush.Color;
              r := Rect(xx + Round(3 * K), MY(it.Y + 10), xx + Round(3 * K) + Cv.TextWidth(b.Kpis[c].Lbl) + Round(3 * K),
                MY(it.Y + 14));
              Cv.RoundRect(r, Round(1.5 * K), Round(1.5 * K));
              Cv.Brush.Style := bsClear;
              Cv.TextOut(r.Left + Round(1.5 * K), r.Top + (r.Height - Cv.TextHeight('Ag')) div 2, b.Kpis[c].Lbl);
            end
            else
            begin
              SetF(UIFontBody, 6.8, False, HexToColor('#334155'));
              Cv.TextOut(xx + Round(3 * K), MY(it.Y + 10.5), b.Kpis[c].Lbl);
            end;
          end;
        end;
      ikTHead, ikRow:
        begin
          b := FDoc.Blocks[it.Block];
          tot := 0;
          for c := 0 to High(b.ColW) do
            tot := tot + b.ColW[c];
          Cv.Brush.Style := bsSolid;
          Cv.Brush.Color := IfThen(it.Kind = ikTHead, HexToColor('#F8FAFC'), clWhite);
          Cv.Pen.Color := HexToColor('#E2E8F0');
          Cv.Rectangle(MX(MG), MY(it.Y), MX(MG + CW) + 1, MY(it.Y + it.H) + 1);
          Cv.Brush.Style := bsClear;
          colX := MG;
          for c := 0 to High(b.ColW) do
          begin
            wmm := CW * b.ColW[c] / Max(1.0, tot);
            cx := MX(colX + PAD);
            r := Rect(MX(colX), MY(it.Y), MX(colX + wmm) - 1, MY(it.Y + it.H));
            if it.Kind = ikTHead then
            begin
              SetF(UIFontHead, PT_HEAD, True, HexToColor('#0F172A'));
              for l := 0 to High(it.Lines[c]) do
                Cv.TextRect(r, cx, MY(it.Y + PAD + l * LineH(PT_HEAD)), it.Lines[c][l]);
            end
            else if c <= High(b.Rows[it.Row]) then
            begin
              if b.Rows[it.Row][c].St >= RS_SEV then
              begin
                SetF(UIFontHead, PT_SMALL, True, clWhite);
                Cv.Brush.Style := bsSolid;
                Cv.Brush.Color := SevColor(b.Rows[it.Row][c].St);
                Cv.Pen.Color := Cv.Brush.Color;
                yy := MY(it.Y + PAD);
                Cv.RoundRect(cx, yy, Min(r.Right - 2, cx + Cv.TextWidth(b.Rows[it.Row][c].T) + Round(3 * K)),
                  yy + Round(LineH(PT_BODY) * K), Round(1.5 * K), Round(1.5 * K));
                Cv.Brush.Style := bsClear;
                Cv.TextRect(r, cx + Round(1.5 * K), yy + (Round(LineH(PT_BODY) * K) - Cv.TextHeight('Ag')) div 2,
                  b.Rows[it.Row][c].T);
              end
              else
              begin
                if b.Rows[it.Row][c].St = RS_MONO then
                  SetF(MonoFont, PT_MONO, False, HexToColor('#334155'))
                else
                  SetF(UIFontBody, PT_BODY, b.Rows[it.Row][c].St in [RS_BOLD, RS_MY, RS_OK],
                    StColor(b.Rows[it.Row][c].St));
                for l := 0 to High(it.Lines[c]) do
                  Cv.TextRect(r, cx, MY(it.Y + PAD + l * LineH(PT_BODY)), it.Lines[c][l]);
                SetF(UIFontBody, PT_SMALL, False, HexToColor('#64748B'));
                for l := 0 to High(it.Subs[c]) do
                  Cv.TextRect(r, cx, MY(it.Y + PAD + Max(1, Length(it.Lines[c])) * LineH(PT_BODY) + l * LineH(PT_SMALL)),
                    it.Subs[c][l]);
              end;
            end;
            colX := colX + wmm;
          end;
        end;
      ikMap:
        begin
          Cv.Brush.Style := bsClear;
          Cv.Pen.Color := HexToColor('#E2E8F0');
          Cv.RoundRect(MX(MG), MY(it.Y), MX(MG + CW), MY(it.Y + it.H - 1), Round(3 * K), Round(3 * K));
          if (it.Block <= High(FMaps)) and (FMaps[it.Block] <> nil) then
            DrawMapThumb(Cv, FMaps[it.Block], MX(MG + 2), MY(it.Y + 2), Round((CW - 4) * K), Round((it.H - 5) * K));
          Cv.Brush.Style := bsClear;
        end;
    end;
  end;
  // chân trang
  SetF(UIFontBody, 6.2, False, HexToColor('#94A3B8'));
  if FHasDoc and FDoc.Clean then
    ft := FDoc.Title
  else
    ft := AppName + ' · ' + FDoc.Title;
  Cv.TextOut(MX(MG), MY(PH - MG + 1), ft);
  ft := Format(_('Trang %d/%d'), [P + 1, FPages]);
  Cv.TextOut(MX(PW - MG) - Cv.TextWidth(ft), MY(PH - MG + 1), ft);
end;

procedure TReportPreview.PaintPages(Sender: TObject);
var
  cv: TCanvas;
  k: Double;
  i, x, y, w, h, vt, vb: Integer;
  r: TRect;
begin
  cv := FPaint.Canvas;
  cv.Brush.Color := HexToColor('#E2E8F0');
  cv.FillRect(0, 0, FPaint.Width, FPaint.Height);
  if FPages = 0 then
  begin
    cv.Font.Name := UIFontBody;
    cv.Font.Size := FS(9);
    cv.Font.Color := ClrMuted;
    r := Rect(S(24), S(24), FPaint.Width - S(24), FPaint.Height);
    cv.TextRect(r, r.Left, r.Top, IfThen(FMsg <> '', FMsg, _('Không có nội dung để xem trước.')));
    Exit;
  end;
  k := Scale;
  w := Round(PW * k);
  h := Round(PH * k);
  x := PageLeft;
  vt := FBox.VertScrollBar.Position;
  vb := vt + FBox.ClientHeight;
  for i := 0 to FPages - 1 do
  begin
    y := PageTop(i);
    if (y + h < vt) or (y > vb) then
      Continue;
    cv.Brush.Style := bsSolid;
    cv.Brush.Color := HexToColor('#CBD5E1');
    cv.Pen.Color := cv.Brush.Color;
    cv.Rectangle(x + 3, y + 3, x + w + 3, y + h + 3);
    cv.Brush.Color := clWhite;
    cv.Pen.Color := HexToColor('#CBD5E1');
    cv.Rectangle(x, y, x + w, y + h);
    cv.ClipRect := Rect(x, y, x + w, y + h);
    cv.Clipping := True;
    DrawPage(cv, i, x, y, k);
    cv.Clipping := False;
  end;
end;

end.
