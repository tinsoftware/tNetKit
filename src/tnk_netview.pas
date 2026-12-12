{ tNetKit – khung "Tổng quan mạng" bên phải thẻ Quét mạng: sau mỗi lần quét tự dựng tổng quan (subnet, card mạng,
  router, DHCP, DNS, NAT / CGNAT qua UPnP, tường lửa, VPN, IPv6, dịch vụ) + phát hiện & khuyến nghị.
  Phần Internet (IP công cộng) chỉ chạy khi bấm "Kiểm tra Internet". Luồng nền không gọi ngược giao diện – Tick() 300 ms. }
unit tnk_netview;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, ExtCtrls, ComCtrls, Dialogs, Clipbrd, Math, StrUtils,
  tnk_types, tnk_ui, tnk_field, tnk_scan, tnk_host, tnk_netinfo;

type
  TNetSumTask = class(TThread)
  protected
    procedure Execute; override;
  public
    Devs: TDeviceArray;        // bản sao – task tự giải phóng
    Online: Boolean;
    Stop: Boolean;
    Res: TNetSummary;
    Done: Boolean;
    constructor Create(const ADevs: TDeviceArray; AOnline: Boolean);
    destructor Destroy; override;
  end;

  TDevsCopyFunc = function(out Target: string): TDeviceArray of object;

  TNetSumPanel = class(TPanel)
  private
    FTask: TNetSumTask;
    FSum: TNetSummary;
    Lbl: TLabel;
    BtnNet, BtnCopy, BtnClose: TTnkButton;
    Lv: TListView;
    MAdv: TMemo;
    FBot: TPanel;
    procedure PanelResize(Sender: TObject);
    procedure NetClick(Sender: TObject);
    procedure CopyClick(Sender: TObject);
    procedure CloseClick(Sender: TObject);
    procedure LvSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
    procedure LvDraw(Sender: TCustomListView; Item: TListItem; SubItem: Integer; State: TCustomDrawState;
      var DefaultDraw: Boolean);
    procedure LvDrawItem(Sender: TCustomListView; Item: TListItem; State: TCustomDrawState; var DefaultDraw: Boolean);
    procedure Fill;
    procedure Start(Online: Boolean);
  public
    Demo: Boolean;
    GetDevs: TDevsCopyFunc;
    OnStatus: TEmitProc;
    OnClose: TNotifyEvent;
    constructor CreatePanel(AOwner: TComponent; AParent: TWinControl);
    destructor Destroy; override;
    { sau khi quét xong: dựng tổng quan (chỉ trong mạng nội bộ) }
    procedure Refresh;
    procedure Tick;
    property Summary: TNetSummary read FSum;
  end;

implementation

uses
  tnk_i18n, tnk_model, tnk_panels;

const
  ROW_SECTION = -1;
  ROW_FIND = 1;
  ROW_DATA = 2;

{ ---------- luồng nền ---------- }

constructor TNetSumTask.Create(const ADevs: TDeviceArray; AOnline: Boolean);
begin
  Devs := ADevs;
  Online := AOnline;
  FreeOnTerminate := False;
  inherited Create(False);
end;

destructor TNetSumTask.Destroy;
begin
  FreeDevices(Devs);
  inherited Destroy;
end;

procedure TNetSumTask.Execute;
var
  h: THostInfo;
begin
  try
    h := CollectHost;
    try
      Res := CollectNetSummary(h, Devs, Online, @Stop);
    finally
      h.Free;
    end;
  except
    Res := nil;
  end;
  Done := True;
end;

{ ---------- khung ---------- }

constructor TNetSumPanel.CreatePanel(AOwner: TComponent; AParent: TWinControl);
var
  hd, bt: TPanel;
  sp: TSplitter;
begin
  inherited Create(AOwner);
  Parent := AParent;
  BevelOuter := bvNone;
  Color := clWhite;
  hd := TPanel.Create(Self);
  hd.Parent := Self;
  hd.Align := alTop;
  hd.Height := S(50);
  hd.BevelOuter := bvNone;
  hd.Color := clWhite;
  Lbl := TLabel.Create(Self);
  Lbl.Parent := hd;
  Lbl.ShowAccelChar := False;
  Lbl.Font.Name := UIFontHead;
  Lbl.Font.Size := FS(11);
  Lbl.Font.Style := [fsBold];
  Lbl.Font.Color := ClrInk;
  Lbl.Caption := _('Tổng quan mạng');
  Lbl.SetBounds(S(12), S(14), S(200), S(24));
  BtnClose := MkBtn(Self, hd, '', 'x', bkLight, 0, @CloseClick);
  BtnClose.Hint := _('Ẩn tổng quan mạng');
  BtnClose.ShowHint := True;
  BtnClose.Width := S(34);
  BtnClose.Anchors := [akTop, akRight];
  BtnClose.Left := hd.ClientWidth - S(40);
  BtnCopy := MkBtn(Self, hd, '', 'copy', bkLight, 0, @CopyClick);
  BtnCopy.Hint := _('Sao chép tổng quan (dán cho đồng nghiệp / trợ lý AI)');
  BtnCopy.ShowHint := True;
  BtnCopy.Width := S(34);
  BtnCopy.Anchors := [akTop, akRight];
  BtnCopy.Left := hd.ClientWidth - S(78);
  BtnNet := MkBtn(Self, hd, _('Kiểm tra Internet'), 'cloud', bkLight, 0, @NetClick);
  BtnNet.Hint := _('Hỏi IP công cộng (api.ipify.org) để biết NAT kép / CGNAT. Chỉ chạy khi bạn bấm.');
  BtnNet.ShowHint := True;
  BtnNet.Anchors := [akTop, akRight];
  BtnNet.Left := hd.ClientWidth - S(84) - BtnNet.Width;
  bt := TPanel.Create(Self);
  bt.Parent := Self;
  bt.Align := alBottom;
  bt.Height := S(120);
  FBot := bt;
  OnResize := @PanelResize;
  bt.BevelOuter := bvNone;
  bt.Color := clWhite;
  bt.BorderSpacing.Around := S(6);
  MAdv := TMemo.Create(Self);
  MAdv.Parent := bt;
  MAdv.Align := alClient;
  MAdv.ReadOnly := True;
  MAdv.WordWrap := True;
  MAdv.ScrollBars := ssAutoVertical;
  MAdv.Color := clWhite;
  sp := TSplitter.Create(Self);
  sp.Parent := Self;
  sp.Align := alBottom;
  Lv := MkLv(Self, Self, [_('Mục'), _('Giá trị')], [150, 260]);
  Lv.OnSelectItem := @LvSelect;
  Lv.OnCustomDrawItem := @LvDrawItem;
  Lv.OnCustomDrawSubItem := @LvDraw;
  MAdv.Text := _('Quét mạng xong, tNetKit tự tổng hợp: dải mạng, card mạng, router, DHCP, DNS, NAT, tường lửa, VPN, IPv6 và dịch vụ trong mạng.');
end;

destructor TNetSumPanel.Destroy;
begin
  if FTask <> nil then
  begin
    FTask.Stop := True;
    FTask.WaitFor;
    FTask.Res.Free;
    FreeAndNil(FTask);
  end;
  FSum.Free;
  inherited Destroy;
end;

procedure TNetSumPanel.Start(Online: Boolean);
var
  devs: TDeviceArray;
  t: string;
  h: THostInfo;
  igd: TIgdInfo;
begin
  if FTask <> nil then
    Exit;
  devs := nil;
  if Assigned(GetDevs) then
    devs := GetDevs(t);
  if Demo then
  begin
    h := DemoHost;
    try
      igd := DemoIgd;
      FSum.Free;
      if Online then
        FSum := BuildNetSummary(h, devs, igd, '203.0.113.45')  {noi18n}
      else
        FSum := BuildNetSummary(h, devs, igd, '');
    finally
      h.Free;
      FreeDevices(devs);
    end;
    Fill;
    Exit;
  end;
  AuditLog('net-summary', IfThen(Online, 'online', 'local'));  {noi18n}
  FTask := TNetSumTask.Create(devs, Online);
  Lbl.Caption := _('Tổng quan mạng – đang tổng hợp…');
  BtnNet.Enabled := False;
end;

procedure TNetSumPanel.Refresh;
begin
  Start(False);
end;

{ màn hình thấp (1280×620): ô lời khuyên nhỏ lại để bảng còn chỗ }
procedure TNetSumPanel.PanelResize(Sender: TObject);
begin
  if FBot <> nil then
    FBot.Height := Max(S(56), Min(S(120), ClientHeight div 4));
end;

procedure TNetSumPanel.NetClick(Sender: TObject);
begin
  Start(True);
end;

procedure TNetSumPanel.CopyClick(Sender: TObject);
begin
  if FSum <> nil then
  begin
    Clipboard.AsText := FSum.ToText;
    if Assigned(OnStatus) then
      OnStatus(_('Đã sao chép tổng quan mạng.'));
  end;
end;

procedure TNetSumPanel.CloseClick(Sender: TObject);
begin
  if Assigned(OnClose) then
    OnClose(Self);
end;

procedure TNetSumPanel.Tick;
begin
  if (FTask = nil) or not FTask.Done then
    Exit;
  FTask.WaitFor;
  if FTask.Res <> nil then
  begin
    FSum.Free;
    FSum := FTask.Res;
  end;
  FreeAndNil(FTask);
  BtnNet.Enabled := True;
  Fill;
end;

function LevelColor(L: TNiLevel): TColor;
begin
  case L of
    nlOk: Result := ClrOk;
    nlWarn: Result := ClrWarn;
    nlRisk: Result := ClrDanger;
  else
    Result := ClrInk;
  end;
end;

procedure TNetSumPanel.Fill;
var
  i, j: Integer;
  it: TListItem;

  procedure Section(const T: string);
  begin
    it := Lv.Items.Add;
    it.Caption := T;
    it.SubItems.Add('');
    it.Data := Pointer(PtrInt(ROW_SECTION));
  end;

begin
  Lbl.Caption := _('Tổng quan mạng');
  Lv.Items.BeginUpdate;
  try
    Lv.Items.Clear;
    if FSum = nil then
      Exit;
    if Length(FSum.Findings) > 0 then
    begin
      Section(Format(_('Phát hiện (%d)'), [Length(FSum.Findings)]));
      for i := 0 to High(FSum.Findings) do
      begin
        it := Lv.Items.Add;
        it.Caption := NiLevelText(FSum.Findings[i].Level);
        it.SubItems.Add(FSum.Findings[i].Title);
        it.Data := Pointer(PtrInt(ROW_FIND * 100000 + i));
      end;
    end;
    for i := 0 to High(FSum.Sections) do
    begin
      Section(FSum.Sections[i].Title);
      for j := 0 to High(FSum.Sections[i].Rows) do
      begin
        it := Lv.Items.Add;
        it.Caption := FSum.Sections[i].Rows[j].Key;
        it.SubItems.Add(FSum.Sections[i].Rows[j].Value);
        it.Data := Pointer(PtrInt(ROW_DATA * 100000 + i * 100 + j));
      end;
    end;
  finally
    Lv.Items.EndUpdate;
  end;
  if FSum.NatNote <> '' then
    MAdv.Text := _('Kiểu NAT: ') + FSum.NatType + LineEnding + FSum.NatNote
  else
    MAdv.Text := _('Chọn một phát hiện để xem cách xử lý.');
end;

procedure TNetSumPanel.LvSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
var
  d, i: PtrInt;
begin
  if not Selected or (Item = nil) or (FSum = nil) then
    Exit;
  d := PtrInt(Item.Data);
  if (d >= ROW_FIND * 100000) and (d < ROW_DATA * 100000) then
  begin
    i := d - ROW_FIND * 100000;
    MAdv.Text := FSum.Findings[i].Title + LineEnding + '→ ' + FSum.Findings[i].Advice;
  end
  else if d >= ROW_DATA * 100000 then
    MAdv.Text := Item.Caption + ': ' + Item.SubItems[0];
end;

procedure TNetSumPanel.LvDraw(Sender: TCustomListView; Item: TListItem; SubItem: Integer; State: TCustomDrawState;
  var DefaultDraw: Boolean);
var
  d, i, j: PtrInt;
  lev: TNiLevel;
begin
  DefaultDraw := True;
  Sender.Canvas.Font.Style := [];
  Sender.Canvas.Font.Color := ClrInk;
  if FSum = nil then
    Exit;
  d := PtrInt(Item.Data);
  if d = ROW_SECTION then
  begin
    Sender.Canvas.Font.Style := [fsBold];
    Sender.Canvas.Font.Color := ClrPrimary;
    Exit;
  end;
  if (d >= ROW_FIND * 100000) and (d < ROW_DATA * 100000) then
    lev := FSum.Findings[d - ROW_FIND * 100000].Level
  else
  begin
    i := (d - ROW_DATA * 100000) div 100;
    j := (d - ROW_DATA * 100000) mod 100;
    if (i > High(FSum.Sections)) or (j > High(FSum.Sections[i].Rows)) then
      Exit;
    lev := FSum.Sections[i].Rows[j].Level;
  end;
  if lev <> nlInfo then
    Sender.Canvas.Font.Color := LevelColor(lev);
end;

procedure TNetSumPanel.LvDrawItem(Sender: TCustomListView; Item: TListItem; State: TCustomDrawState;
  var DefaultDraw: Boolean);
begin
  LvDraw(Sender, Item, 0, State, DefaultDraw);
end;

end.
