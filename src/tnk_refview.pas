{ tNetKit – Công cụ › Tra cứu (sổ tay hiện trường): cáp đồng, cáp quang, dải IP đặc biệt, cổng dịch vụ…
  Nội dung = docs/tra-cuu.md (vi) + docs/reference.md (en) → scripts/build-guide.sh → bản khối GDOC_REFVI / GDOC_REFEN
  (assets/tnk_guide.res), vẽ bằng TGuideView (chung cửa sổ Hướng dẫn). Bố cục: trái = ô tìm · mục lục · ngôn ngữ · in;
  phải = nội dung. Link trong bài: '#mục' · 'tra-cuu.md#…' / 'reference.md#…' · 'huong-dan-su-dung.md#…' (mở Hướng dẫn) ·
  'tool:<công cụ>' / 'page:<thẻ>' (OnApp – cửa sổ chính chuyển tới công cụ / thẻ đó) · http(s). Mỗi chủ đề cùng một khung:
  thẻ bỏ túi → thuật ngữ → phân loại & thông số → thi công → kiểm tra → lỗi thường gặp → liên quan trong tNetKit → chuẩn. }
unit tnk_refview;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, StrUtils, Math, Controls, Graphics, StdCtrls, ExtCtrls, ComCtrls, LCLType, LCLIntf, tnk_field,
  tnk_guideform, tnk_combo;

type
  TRefAppEvent = procedure(const Target: string) of object;

  { TRefPanel }

  TRefPanel = class(TPanel)
  private
    FVi, FSync, FLoaded: Boolean;
    FLeft: TPanel;
    FFind: TEdit;
    FFindMsg: TLabel;
    FToc: TTreeView;
    FLang: TTnkCombo;
    FView: TGuideView;
    FOnApp: TRefAppEvent;
    procedure Load;
    procedure TocSel(Sender: TObject);
    procedure TocDraw(Sender: TCustomTreeView; Node: TTreeNode; State: TCustomDrawState; var DefaultDraw: Boolean);
    procedure ViewSec(Index: Integer);
    procedure ViewLink(const Target: string);
    procedure FindKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure LangChange(Sender: TObject);
    procedure WebClick(Sender: TObject);
  public
    constructor CreateRef(AOwner: TComponent; AParent: TWinControl);
    { nhảy tới mục: id hoặc số ('2' = 2. Cáp quang, '1.4' = 1.4 Chuẩn bấm) }
    procedure GoAnchor(const Anchor: string);
    property OnApp: TRefAppEvent read FOnApp write FOnApp;
  end;

implementation

uses
  tnk_ui, tnk_i18n, tnk_guide;

constructor TRefPanel.CreateRef(AOwner: TComponent; AParent: TWinControl);
var
  y: Integer;
  pn: TPanel;
  lb: TLabel;
  bt: TTnkButton;
begin
  inherited Create(AOwner);
  Parent := AParent;
  Align := alClient;
  BevelOuter := bvNone;
  Color := clWhite;
  ParentColor := False;
  FVi := IsVi;

  FLeft := TPanel.Create(Self);
  FLeft.Parent := Self;
  FLeft.Align := alLeft;
  FLeft.Width := S(270);
  FLeft.BevelOuter := bvNone;
  FLeft.Color := ClrSoft;
  FLeft.ParentColor := False;

  pn := TPanel.Create(Self);
  pn.Parent := FLeft;
  pn.Align := alTop;
  pn.BevelOuter := bvNone;
  pn.ParentColor := True;
  y := S(12);
  FFind := TEdit.Create(Self);
  FFind.Parent := pn;
  FFind.SetBounds(S(12), y, FLeft.Width - S(24), S(30));
  FFind.TextHint := _('Tìm trong tra cứu…');
  FFind.OnKeyDown := @FindKeyDown;
  Inc(y, S(32));
  FFindMsg := TLabel.Create(Self);
  FFindMsg.Parent := pn;
  FFindMsg.AutoSize := False;
  FFindMsg.SetBounds(S(14), y, FLeft.Width - S(28), S(18));
  FFindMsg.Font.Color := ClrMuted;
  FFindMsg.Font.Size := FS(8);
  Inc(y, S(20));
  lb := TLabel.Create(Self);
  lb.Parent := pn;
  lb.Caption := _('Chủ đề');
  lb.Font.Name := UIFontHead;
  lb.Font.Style := [fsBold];
  lb.Font.Color := ClrMuted;
  lb.Font.Size := FS(8);
  lb.SetBounds(S(14), y, S(200), S(18));
  Inc(y, S(22));
  pn.Height := y;

  // chân: ngôn ngữ nội dung + bản in (HTML trong trình duyệt – mang ra hiện trường)
  pn := TPanel.Create(Self);
  pn.Parent := FLeft;
  pn.Align := alBottom;
  pn.BevelOuter := bvNone;
  pn.ParentColor := True;
  lb := TLabel.Create(Self);
  lb.Parent := pn;
  lb.Caption := _('Ngôn ngữ nội dung');
  lb.Font.Color := ClrMuted;
  lb.SetBounds(S(14), S(10), S(200), S(18));
  FLang := TTnkCombo.Create(Self);
  FLang.Parent := pn;
  FLang.Items.Add('Tiếng Việt');  {noi18n}
  FLang.Items.Add('English');
  FLang.SetBounds(S(12), S(30), FLeft.Width - S(24), S(28));
  FLang.OnChange := @LangChange;
  bt := TTnkButton.Create(Self);
  bt.Parent := pn;
  bt.Kind := bkLight;
  bt.Icon := 'external-link';
  bt.Caption := _('Mở trong trình duyệt (in)');
  bt.SetBounds(S(12), S(66), FLeft.Width - S(24), S(32));
  bt.OnClick := @WebClick;
  pn.Height := S(108);

  FToc := TTreeView.Create(Self);
  FToc.Parent := FLeft;
  FToc.Align := alClient;
  FToc.BorderStyle := bsNone;
  FToc.BorderSpacing.Left := S(4);
  FToc.Color := ClrSoft;
  FToc.Font.Name := UIFontBody;
  FToc.Font.Size := FS(9);
  FToc.Font.Color := ClrText;
  FToc.ReadOnly := True;
  FToc.HideSelection := False;
  FToc.Indent := S(14);
  FToc.DefaultItemHeight := S(26);
  FToc.Options := FToc.Options - [tvoThemedDraw, tvoShowButtons, tvoShowRoot, tvoShowLines] + [tvoRowSelect, tvoHotTrack];
  FToc.SelectionColor := ClrPrimary;
  FToc.SelectionFontColor := clWhite;
  FToc.SelectionFontColorUsed := True;
  FToc.ScrollBars := ssAutoVertical;
  FToc.ToolTips := True;
  FToc.OnSelectionChanged := @TocSel;
  FToc.OnCustomDrawItem := @TocDraw;

  FView := TGuideView.Create(Self);
  FView.Parent := Self;
  FView.Align := alClient;
  FView.OnSection := @ViewSec;
  FView.OnLink := @ViewLink;
  Load;
end;

procedure TRefPanel.Load;
var
  i: Integer;
  par, nd: TTreeNode;
begin
  if FVi then
    FView.SetDoc(GuideDoc(gpRefVi))
  else
    FView.SetDoc(GuideDoc(gpRefEn));
  FLoaded := True;
  FLang.ItemIndex := IfThen(FVi, 0, 1);
  FView.ScrollTo(0);
  FSync := True;
  FToc.Items.BeginUpdate;
  try
    FToc.Items.Clear;
    par := nil;
    for i := 0 to FView.SecCount - 1 do
    begin
      if (FView.SecLevel(i) = 0) or (par = nil) then
      begin
        nd := FToc.Items.Add(nil, FView.SecTitle(i));
        par := nd;
      end
      else
        nd := FToc.Items.AddChild(par, FView.SecTitle(i));
      nd.Data := Pointer(PtrInt(i));
    end;
    // mở sẵn chủ đề đầu, các chủ đề khác thu gọn – danh sách ngắn, dễ thấy cả 4 chủ đề
    nd := FToc.Items.GetFirstNode;
    while nd <> nil do
    begin
      nd.Expanded := nd = FToc.Items.GetFirstNode;
      nd := nd.GetNextSibling;
    end;
  finally
    FToc.Items.EndUpdate;
    FSync := False;
  end;
  FFindMsg.Caption := '';
end;

procedure TRefPanel.GoAnchor(const Anchor: string);
var
  i, k: Integer;
  pre: string;
begin
  i := FView.SectionOf(Anchor);
  if (i < 0) and (Pos('.', Anchor) > 0) then
  begin
    // '1.4' → mục con có id '14-…' (id kiểu GitHub bỏ dấu chấm)
    pre := StringReplace(Anchor, '.', '', [rfReplaceAll]) + '-';
    for k := 0 to FView.SecCount - 1 do
      if StartsText(pre, FView.SecId(k)) then
      begin
        i := k;
        Break;
      end;
  end;
  if i < 0 then
    Exit;
  FView.GoSection(i);
  ViewSec(i);
end;

procedure TRefPanel.TocSel(Sender: TObject);
begin
  if FSync or (FToc.Selected = nil) then
    Exit;
  FSync := True;
  try
    if FToc.Selected.Level = 0 then
      FToc.Selected.Expanded := True;
    FView.GoSection(PtrInt(FToc.Selected.Data));
  finally
    FSync := False;
  end;
end;

procedure TRefPanel.TocDraw(Sender: TCustomTreeView; Node: TTreeNode; State: TCustomDrawState; var DefaultDraw: Boolean);
begin
  if Node.Level = 0 then
    Sender.Canvas.Font.Style := [fsBold]
  else
    Sender.Canvas.Font.Style := [];
  DefaultDraw := True;
end;

{ cuộn nội dung → đánh dấu mục đang đọc ở mục lục (mở chủ đề chứa mục đó) }
procedure TRefPanel.ViewSec(Index: Integer);
var
  nd: TTreeNode;
begin
  if FSync then
    Exit;
  FSync := True;
  try
    nd := FToc.Items.GetFirstNode;
    while nd <> nil do
    begin
      if PtrUInt(nd.Data) = PtrUInt(Index) then
      begin
        if nd.Parent <> nil then
          nd.Parent.Expanded := True;
        nd.Selected := True;
        nd.MakeVisible;
        Exit;
      end;
      nd := nd.GetNext;
    end;
    FToc.Selected := nil;
  finally
    FSync := False;
  end;
end;

procedure TRefPanel.ViewLink(const Target: string);
var
  fn, anc: string;
  k: Integer;
begin
  if StartsText('http://', Target) or StartsText('https://', Target) then   {noi18n}
  begin
    OpenURL(Target);
    Exit;
  end;
  if StartsText('tool:', Target) or StartsText('page:', Target) then   {noi18n}
  begin
    if Assigned(FOnApp) then
      FOnApp(Target);
    Exit;
  end;
  k := Pos('#', Target);
  if k > 0 then
  begin
    fn := Copy(Target, 1, k - 1);
    anc := Copy(Target, k + 1, MaxInt);
  end
  else
  begin
    fn := Target;
    anc := '';
  end;
  fn := LowerCase(ExtractFileName(fn));
  if (fn = 'tra-cuu.md') or (fn = 'reference.md') then   {noi18n}
  begin
    if (fn = 'tra-cuu.md') <> FVi then   {noi18n}
    begin
      FVi := fn = 'tra-cuu.md';   {noi18n}
      Load;
    end;
    if anc <> '' then
      GoAnchor(anc);
  end
  else if (fn = 'huong-dan-su-dung.md') or (fn = 'user-guide.md') then   {noi18n}
    ShowGuide(gkUser, anc)
  else if fn = 'huong-dan-dong-lenh.md' then   {noi18n}
    ShowGuide(gkCli, anc);
end;

procedure TRefPanel.FindKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key <> VK_RETURN then
    Exit;
  Key := 0;
  if FView.FindNext(FFind.Text) then
  begin
    FFindMsg.Font.Color := ClrMuted;
    FFindMsg.Caption := _('Enter / F3: kết quả kế');
  end
  else if Trim(FFind.Text) <> '' then
  begin
    FFindMsg.Font.Color := ClrDanger;
    FFindMsg.Caption := _('Không tìm thấy.');
  end
  else
    FFindMsg.Caption := '';
end;

procedure TRefPanel.LangChange(Sender: TObject);
begin
  if (FLang.ItemIndex = 0) <> FVi then
  begin
    FVi := FLang.ItemIndex = 0;
    Load;
  end;
end;

procedure TRefPanel.WebClick(Sender: TObject);
var
  f: string;
begin
  if FVi then
    f := GuideFile(gpRefVi)
  else
    f := GuideFile(gpRefEn);
  if f <> '' then
    OpenDocument(f);
end;

end.
