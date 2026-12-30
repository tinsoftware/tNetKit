{ tNetKit – trang Bảo mật › Lỗ hổng đã công bố (TCvePanel): thiết bị đã khai báo hãng / sản phẩm / firmware (CPE 2.3), số CVE theo
  mức CVSS, CVE đang bị khai thác (CISA KEV) nổi bật, khuyến nghị; TRA NVD (một thiết bị – miễn phí), Kiểm tra tất cả + tự kiểm
  tra hằng ngày & cảnh báo CVE KEV mới (PRO pfCveWatch), Thêm / Sửa (CPE người dùng sửa được), Nhận diện (SNMP sysDescr, UPnP,
  SSH, HTTP Server – chỉ đọc, theo phạm vi quét), Cài đặt (khoá API NVD lưu cục bộ, số ngày nhớ đệm). Tra / nhận diện ở luồng
  nền trên bản sao – không chặn giao diện. Không quét lỗ hổng, không khai thác – chỉ đối chiếu dữ liệu công khai. Lõi: tnk_cve. }
unit tnk_cveview;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, ExtCtrls, ComCtrls, Dialogs, LCLIntf, Math, StrUtils, Clipbrd,
  tnk_types, tnk_ui, tnk_watch, tnk_panels, tnk_cve;

type
  TCveThread = class(TThread)
  protected
    procedure Execute; override;
  public
    Devs: TList;              // bản sao TCveDev (luồng sở hữu tới khi giao diện lấy lại)
    ApiKeyEnc: string;
    CacheDays: Integer;
    Force: Boolean;
    IdentIp: string;          // <> '' → nhận diện thay vì tra NVD
    Ev, Src, Part, Vendor, Product, Version, Err: string;
    Ok: Boolean;
    NewKev: TStringList;      // "khoá=CVE"
    Errs: TStringList;
    Done, Total: Integer;
    constructor Create;
    destructor Destroy; override;
  end;

  TCvePanel = class(TPanel)
  private
    FBook: TCveBook;
    FDemo: Boolean;
    FTh: TCveThread;
    FAuto: Boolean;
    FIdentKey: string;
    FTimer: TTimer;
    FNextAuto: QWord;
    FSelInit: Boolean;
    FSel: TCveDev;
    FTop: TPanel;            // thiết bị đang xem (GTK có thể chưa báo Selected khi chọn bằng mã)
    BtnCheck, BtnAll, BtnIdent: TTnkButton;
    LblInfo: TLabel;
    LvDev, LvCve: TListView;
    MInfo: TMemo;
    procedure CheckClick(Sender: TObject);
    procedure AllClick(Sender: TObject);
    procedure AddClick(Sender: TObject);
    procedure EditClick(Sender: TObject);
    procedure IdentClick(Sender: TObject);
    procedure DelClick(Sender: TObject);
    procedure CfgClick(Sender: TObject);
    procedure CopyClick(Sender: TObject);
    procedure DevSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
    procedure CveSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
    procedure CveDbl(Sender: TObject);
    procedure DevDraw(Sender: TCustomListView; Item: TListItem; SubItem: Integer; State: TCustomDrawState; var DefaultDraw: Boolean);
    procedure CveDraw(Sender: TCustomListView; Item: TListItem; SubItem: Integer; State: TCustomDrawState; var DefaultDraw: Boolean);
    procedure TimerTick(Sender: TObject);
    procedure PanelResize(Sender: TObject);
    procedure StartCheck(const Keys: array of string; AForce, AAuto: Boolean);
    procedure FillDevs;
    procedure FillCves;
    procedure SaveBook;
    procedure Say(const Msg: string);
    function SelDev: TCveDev;
    function EditDev(D: TCveDev; IsNew: Boolean): Boolean;
  public
    OnStatus: TEmitProc;
    OnAlerts: TAlertsEvent;
    constructor CreatePanel(AOwner: TComponent; AParent: TWinControl; ADemo: Boolean);
    destructor Destroy; override;
    { mở từ Chi tiết thiết bị: chọn thiết bị, chưa có thì mở hộp Thêm điền sẵn }
    procedure ShowDevice(const Key, Ip, AName, Vendor: string);
  end;

implementation

uses
  tnk_i18n, tnk_sys, tnk_model, tnk_pro, tnk_proform, tnk_formkit, tnk_combo, tnk_field, tnk_services;

function CloneDev(D: TCveDev): TCveDev;
begin
  Result := TCveDev.Create;
  Result.Key := D.Key;
  Result.Ip := D.Ip;
  Result.Name := D.Name;
  Result.Part := D.Part;
  Result.Vendor := D.Vendor;
  Result.Product := D.Product;
  Result.Version := D.Version;
  Result.Cpe := D.Cpe;
  Result.Source := D.Source;
  Result.Evidence := D.Evidence;
  Result.Checked := D.Checked;
  Result.Err := D.Err;
  Result.Total := D.Total;
  Result.Items := Copy(D.Items);
  Result.KevKnown := D.KevKnown;
end;

{ ---------------------------------------------------------------- luồng nền }

constructor TCveThread.Create;
begin
  inherited Create(True);
  FreeOnTerminate := False;
  Devs := TList.Create;
  NewKev := TStringList.Create;
  Errs := TStringList.Create;
end;

destructor TCveThread.Destroy;
var
  i: Integer;
begin
  for i := 0 to Devs.Count - 1 do
    TCveDev(Devs[i]).Free;
  Devs.Free;
  NewKev.Free;
  Errs.Free;
  inherited Destroy;
end;

procedure TCveThread.Execute;
var
  b: TCveBook;
  kev, nk: TStringList;
  i, j: Integer;
  e, kerr: string;
begin
  if IdentIp <> '' then
  begin
    Ok := IdentifyDevice(IdentIp, Ev, Src, Part, Vendor, Product, Version, Err);
    Exit;
  end;
  b := TCveBook.Create;
  kev := TStringList.Create;
  nk := TStringList.Create;
  try
    b.ApiKeyEnc := ApiKeyEnc;
    b.CacheDays := CacheDays;
    Total := Devs.Count;
    LoadKev(kev, False, kerr);
    if kerr <> '' then
      Errs.Add(kerr);
    for i := 0 to Devs.Count - 1 do
    begin
      if Terminated then
        Break;
      nk.Clear;
      if CheckCveDev(TCveDev(Devs[i]), b, Force, kev, nk, e) then
      begin
        for j := 0 to nk.Count - 1 do
          NewKev.Add(TCveDev(Devs[i]).Key + '=' + nk[j]);
      end
      else
        Errs.Add(TCveDev(Devs[i]).Title + ': ' + e);
      Done := i + 1;
    end;
    Ok := True;
  finally
    nk.Free;
    kev.Free;
    b.Free;
  end;
end;

{ ---------------------------------------------------------------- trang }

constructor TCvePanel.CreatePanel(AOwner: TComponent; AParent: TWinControl; ADemo: Boolean);
var
  bar, rp, tp: TPanel;
  pk: TSvcThreadPark;
  x: Integer;
  b: TTnkButton;
  sp: TSplitter;
begin
  inherited Create(AOwner);
  Parent := AParent;
  Align := alClient;
  BevelOuter := bvNone;
  Color := ClrBg;
  FDemo := ADemo;
  FBook := TCveBook.Create;
  if FDemo then
    DemoCveBook(FBook)
  else
    FBook.Load(CveFile);
  CveShared := FBook;
  bar := TPanel.Create(Self);
  bar.Parent := Self;
  bar.Align := alTop;
  bar.Height := S(50);
  bar.BevelOuter := bvNone;
  bar.Color := ClrBg;
  BtnCheck := MkBtn(Self, bar, _('Tra NVD'), 'search', bkPrimary, S(12), @CheckClick);
  BtnCheck.Upper := True;
  BtnCheck.FitWidth;
  BtnCheck.Hint := _('Đối chiếu thiết bị đang chọn với NVD (CVE) và danh mục CISA KEV – chỉ đọc dữ liệu công khai, không quét thiết bị.');
  BtnCheck.ShowHint := True;
  x := BtnCheck.Left + BtnCheck.Width + S(6);
  BtnAll := MkBtn(Self, bar, _('Kiểm tra tất cả') + ProSuffix, 'list-checks', bkLight, x, @AllClick);
  BtnAll.Hint := _('Đối chiếu mọi thiết bị một lượt (NVD giới hạn lượt: khoảng 6 giây mỗi thiết bị khi không có khoá API).');
  BtnAll.ShowHint := True;
  x := BtnAll.Left + BtnAll.Width + S(6);
  b := MkBtn(Self, bar, _('Thêm…'), 'plus', bkLight, x, @AddClick);
  b.Hint := _('Khai báo thiết bị: hãng, sản phẩm / model, phiên bản firmware → tên CPE.');
  b.ShowHint := True;
  x := b.Left + b.Width + S(6);
  b := MkBtn(Self, bar, _('Sửa…'), 'pencil', bkLight, x, @EditClick);
  b.Hint := _('Sửa hãng / sản phẩm / phiên bản / CPE của thiết bị đang chọn.');
  b.ShowHint := True;
  x := b.Left + b.Width + S(6);
  BtnIdent := MkBtn(Self, bar, _('Nhận diện'), 'fingerprint', bkLight, x, @IdentClick);
  BtnIdent.Hint := _('Đọc SNMP sysDescr (community đã cấu hình), mô tả UPnP, dòng chào SSH, tiêu đề Server HTTP để đề xuất CPE – chỉ đọc, theo phạm vi quét.');
  BtnIdent.ShowHint := True;
  x := BtnIdent.Left + BtnIdent.Width + S(6);
  b := MkBtn(Self, bar, '', 'trash-2', bkLight, x, @DelClick);
  b.IconOnly := True;
  b.Width := S(36);
  b.Hint := _('Bỏ thiết bị khỏi danh sách đối chiếu');
  b.ShowHint := True;
  x := b.Left + b.Width + S(6);
  b := MkBtn(Self, bar, '', 'settings-2', bkLight, x, @CfgClick);
  b.IconOnly := True;
  b.Width := S(36);
  b.Hint := _('Cài đặt: khoá API NVD, số ngày nhớ đệm, tự kiểm tra hằng ngày');
  b.ShowHint := True;
  x := b.Left + b.Width + S(6);
  b := MkBtn(Self, bar, '', 'copy', bkLight, x, @CopyClick);
  b.IconOnly := True;
  b.Width := S(36);
  b.Hint := _('Sao chép kết quả');
  b.ShowHint := True;
  LblInfo := TLabel.Create(Self);
  LblInfo.Parent := bar;
  LblInfo.ShowAccelChar := False;
  LblInfo.AutoSize := False;
  LblInfo.Anchors := [akLeft, akTop, akRight];
  LblInfo.Left := b.Left + b.Width + S(14);
  LblInfo.SetBounds(LblInfo.Left, S(8), Max(S(80), bar.ClientWidth - LblInfo.Left - S(12)), S(36));
  LblInfo.Layout := tlCenter;
  LblInfo.WordWrap := True;
  LblInfo.Font.Color := ClrMuted;
  rp := TPanel.Create(Self);
  rp.Parent := Self;
  rp.Align := alRight;
  rp.Width := S(340);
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
  tp := TPanel.Create(Self);
  tp.Parent := Self;
  tp.Align := alTop;
  tp.Top := bar.Top + bar.Height + 1;
  tp.Height := S(190);
  tp.BevelOuter := bvNone;
  tp.Color := ClrBg;
  LvDev := MkLv(Self, tp, [_('Thiết bị'), 'CPE', _('Nghiêm trọng'), _('Cao'), _('Trung bình'), _('Thấp'), 'KEV', _('Kiểm tra lúc')],  {noi18n}
    [180, 270, 95, 55, 85, 55, 50, 110]);
  FTop := tp;
  LvDev.OnSelectItem := @DevSelect;
  LvDev.OnCustomDrawSubItem := @DevDraw;
  sp := TSplitter.Create(Self);
  sp.Parent := Self;
  sp.Align := alTop;
  sp.Top := tp.Top + tp.Height + 1;
  sp.Height := S(5);
  LvCve := MkLv(Self, Self, ['CVE', _('Điểm'), _('Mức'), 'KEV', _('Công bố'), _('Mô tả')], [130, 55, 105, 135, 90, 520]);  {noi18n}
  LvCve.OnSelectItem := @CveSelect;
  LvCve.OnDblClick := @CveDbl;
  LvCve.OnCustomDrawSubItem := @CveDraw;
  OnResize := @PanelResize;
  FTimer := TTimer.Create(Self);
  FTimer.Interval := 400;
  FTimer.OnTimer := @TimerTick;
  FTimer.Enabled := True;
  FNextAuto := GetTickCount64 + 90000;   // tự kiểm tra hằng ngày: xét lần đầu sau khi mở app 1,5 phút
  pk := TSvcThreadPark(SvcTake('cveview'));  {noi18n}
  if pk <> nil then
  begin
    FTh := TCveThread(pk.Th);   // luồng kiểm tra vẫn chạy từ cửa sổ trước (tnk_services)
    FNextAuto := pk.NextAuto;
    pk.Th := nil;
    pk.Free;
    if FTh <> nil then
    begin
      BtnCheck.Enabled := False;
      BtnAll.Enabled := False;
      BtnIdent.Enabled := False;
      LblInfo.Caption := _('Đang tra NVD…');
    end;
  end;
  FillDevs;
  if FBook.Count > 0 then
    FSel := FBook.Dev(0);
  FillCves;
end;

destructor TCvePanel.Destroy;
var
  pk: TSvcThreadPark;
begin
  if SvcRebuilding then
  begin
    pk := TSvcThreadPark.Create;   // dựng lại cửa sổ: giữ luồng & lịch tự kiểm tra cho panel mới
    pk.Th := FTh;
    pk.NextAuto := FNextAuto;
    FTh := nil;
    SvcPark('cveview', pk);  {noi18n}
  end;
  if FTh <> nil then
  begin
    FTh.Terminate;
    FTh.WaitFor;
    FreeAndNil(FTh);
  end;
  if CveShared = FBook then
    CveShared := nil;
  FBook.Free;
  inherited Destroy;
end;

procedure TCvePanel.PanelResize(Sender: TObject);
begin
  // bảng thiết bị ~40% chiều cao: màn hình thấp (1280×620) vẫn còn chỗ cho danh sách CVE
  if FTop <> nil then
    FTop.Height := EnsureRange((ClientHeight - S(56)) * 40 div 100, S(100), S(260));
end;

procedure TCvePanel.Say(const Msg: string);
begin
  if Assigned(OnStatus) then
    OnStatus(Msg);
end;

procedure TCvePanel.SaveBook;
begin
  if not FDemo then
    FBook.Save(CveFile);
end;

function TCvePanel.SelDev: TCveDev;
begin
  Result := nil;
  if (LvDev.Selected <> nil) and (LvDev.Selected.Data <> nil) then
    Result := TCveDev(LvDev.Selected.Data)
  else if (FSel <> nil) and (FBook.Devs.IndexOf(FSel) >= 0) then
    Result := FSel;
end;

procedure TCvePanel.FillDevs;
var
  i, kev: Integer;
  it: TListItem;
  d, sel: TCveDev;
begin
  sel := SelDev;
  kev := 0;
  LvDev.Items.BeginUpdate;
  try
    LvDev.Items.Clear;
    for i := 0 to FBook.Count - 1 do
    begin
      d := FBook.Dev(i);
      it := LvDev.Items.Add;
      it.Caption := d.Title;
      it.SubItems.Add(IfThen(d.EffCpe <> '', d.EffCpe, _('(chưa khai báo)')));
      if d.Checked > 0 then
      begin
        it.SubItems.Add(IntToStr(d.CountSev(4)));
        it.SubItems.Add(IntToStr(d.CountSev(3)));
        it.SubItems.Add(IntToStr(d.CountSev(2)));
        it.SubItems.Add(IntToStr(d.CountSev(1)));
        it.SubItems.Add(IntToStr(d.KevCount));
        it.SubItems.Add(FormatDateTime('dd"/"mm hh:nn', d.Checked));
        Inc(kev, d.KevCount);
      end
      else
      begin
        it.SubItems.Add('–');
        it.SubItems.Add('–');
        it.SubItems.Add('–');
        it.SubItems.Add('–');
        it.SubItems.Add('–');
        it.SubItems.Add(IfThen(d.Err <> '', _('lỗi'), _('chưa tra')));
      end;
      it.Data := d;
      if d = sel then
        it.Selected := True;
    end;
  finally
    LvDev.Items.EndUpdate;
  end;
  if FTh = nil then
  begin
    if FBook.Count = 0 then
      LblInfo.Caption := _('Thêm thiết bị (hãng / model / firmware) để đối chiếu lỗ hổng đã công bố.')
    else if kev > 0 then
      LblInfo.Caption := Format(_('KEV: %d CVE đang bị khai thác – ưu tiên cập nhật'), [kev])
    else
      LblInfo.Caption := Format(_('%d thiết bị · dữ liệu NVD + CISA KEV'), [FBook.Count]) +
        IfThen(FBook.Auto and ProAllowed(pfCveWatch), ' · ' + _('tự kiểm tra hằng ngày'), '');
  end;
end;

procedure TCvePanel.FillCves;
var
  d: TCveDev;
  i: Integer;
  it: TListItem;
begin
  d := SelDev;
  LvCve.Items.BeginUpdate;
  try
    LvCve.Items.Clear;
    if d <> nil then
      for i := 0 to High(d.Items) do
      begin
        it := LvCve.Items.Add;
        it.Caption := d.Items[i].Id;
        it.SubItems.Add(IfThen(d.Items[i].Score >= 0, FormatFloat('0.0', d.Items[i].Score), '–'));
        it.SubItems.Add(SevName(d.Items[i].Sev));
        it.SubItems.Add(IfThen(d.Items[i].Kev, _('đang bị khai thác'), ''));
        it.SubItems.Add(d.Items[i].Published);
        it.SubItems.Add(d.Items[i].Desc);
        it.Data := Pointer(PtrUInt(i + 1));
      end;
  finally
    LvCve.Items.EndUpdate;
  end;
  if d = nil then
    MInfo.Text := _('Đối chiếu thiết bị trong Kho thiết bị với lỗ hổng đã công bố – CHỈ dữ liệu công khai, không quét, không khai thác:') + LineEnding + LineEnding +
      _('1. Thêm… thiết bị: hãng, model, phiên bản firmware (xem trang quản trị / nhãn thiết bị) – hoặc Nhận diện (SNMP, UPnP, SSH, HTTP).') + LineEnding +
      _('2. tNetKit dựng tên CPE 2.3 (sửa được) và tra NVD (Viện Tiêu chuẩn & Công nghệ Mỹ).') + LineEnding +
      _('3. Mức theo điểm CVSS: nghiêm trọng ≥ 9,0 · cao 7,0–8,9 · trung bình 4,0–6,9 · thấp < 4,0. KEV = CISA xác nhận đang bị khai thác thực tế – làm trước.')
  else
    MInfo.Text := d.Title + LineEnding + 'CPE: ' + d.EffCpe + LineEnding +  {noi18n}
      IfThen(d.Err <> '', _('Lỗi: ') + d.Err + LineEnding, '') +
      IfThen(d.Evidence <> '', _('Nhận diện: ') + d.Evidence + LineEnding, '') + LineEnding + CveAdvice(d);
end;

procedure TCvePanel.DevSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
begin
  if Selected and (Item <> nil) then
  begin
    FSel := TCveDev(Item.Data);
    FillCves;
  end;
end;

procedure TCvePanel.CveSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
var
  d: TCveDev;
  i: Integer;
  x: TCveItem;
begin
  d := SelDev;
  if not Selected or (d = nil) then
    Exit;
  i := Integer(PtrUInt(Item.Data)) - 1;
  if (i < 0) or (i > High(d.Items)) then
    Exit;
  x := d.Items[i];
  MInfo.Text := x.Id + ' · ' + SevName(x.Sev) + IfThen(x.Score >= 0, ' ' + FormatFloat('0.0', x.Score), '') +
    IfThen(x.CvssVer <> '', ' (CVSS ' + x.CvssVer + ')', '') + LineEnding +  {noi18n}
    _('Công bố: ') + x.Published + IfThen(x.Status <> '', ' · NVD: ' + x.Status, '') + LineEnding +  {noi18n}
    IfThen(x.Kev, Format(_('CISA KEV: đưa vào %s, hạn khắc phục %s'), [x.KevAdded, IfThen(x.KevDue <> '', x.KevDue, '–')]) +
      IfThen(x.Ransom, ' · ' + _('đã bị dùng trong mã độc tống tiền'), '') + LineEnding, '') +
    IfThen(x.Vector <> '', x.Vector + LineEnding, '') + LineEnding + x.Desc + LineEnding + LineEnding +
    NVD_DETAIL + x.Id + LineEnding + StringReplace(x.Refs, ' ', LineEnding, [rfReplaceAll]) + LineEnding + LineEnding +
    _('Bấm đúp để mở trang NVD.');
end;

procedure TCvePanel.CveDbl(Sender: TObject);
begin
  if LvCve.Selected <> nil then
    OpenURL(NVD_DETAIL + LvCve.Selected.Caption);
end;

function SevClr(Sev: Integer): TColor;
begin
  case Sev of
    4: Result := ClrDanger;
    3: Result := ClrWarn;
    2: Result := ClrText;
  else
    Result := ClrMuted;
  end;
end;

procedure TCvePanel.DevDraw(Sender: TCustomListView; Item: TListItem; SubItem: Integer; State: TCustomDrawState;
  var DefaultDraw: Boolean);
begin
  DefaultDraw := True;
  Sender.Canvas.Font.Color := ClrText;
  if (SubItem < 1) or (SubItem > Item.SubItems.Count) then
    Exit;
  if (SubItem = 2) and (Item.SubItems[1] <> '0') and (Item.SubItems[1] <> '–') then
    Sender.Canvas.Font.Color := ClrDanger
  else if (SubItem = 3) and (Item.SubItems[2] <> '0') and (Item.SubItems[2] <> '–') then
    Sender.Canvas.Font.Color := ClrWarn
  else if (SubItem = 6) and (Item.SubItems[5] <> '0') and (Item.SubItems[5] <> '–') then
    Sender.Canvas.Font.Color := ClrDanger
  else if SubItem = 1 then
    Sender.Canvas.Font.Color := ClrMuted;
end;

procedure TCvePanel.CveDraw(Sender: TCustomListView; Item: TListItem; SubItem: Integer; State: TCustomDrawState;
  var DefaultDraw: Boolean);
var
  d: TCveDev;
  i: Integer;
begin
  DefaultDraw := True;
  Sender.Canvas.Font.Color := ClrText;
  d := SelDev;
  i := Integer(PtrUInt(Item.Data)) - 1;
  if (d = nil) or (i < 0) or (i > High(d.Items)) then
    Exit;
  if SubItem in [1, 2] then
    Sender.Canvas.Font.Color := SevClr(d.Items[i].Sev)
  else if SubItem = 3 then
    Sender.Canvas.Font.Color := ClrDanger
  else if SubItem = 5 then
    Sender.Canvas.Font.Color := ClrMuted;
end;

procedure TCvePanel.StartCheck(const Keys: array of string; AForce, AAuto: Boolean);
var
  i: Integer;
  d: TCveDev;
begin
  if FTh <> nil then
    Exit;
  if FDemo then
  begin
    Say(_('Bản mẫu: dữ liệu minh hoạ, không tra NVD.'));
    Exit;
  end;
  FTh := TCveThread.Create;
  FTh.ApiKeyEnc := FBook.ApiKeyEnc;
  FTh.CacheDays := FBook.CacheDays;
  FTh.Force := AForce;
  for i := 0 to High(Keys) do
  begin
    d := FBook.Find(Keys[i]);
    if d <> nil then
      FTh.Devs.Add(CloneDev(d));
  end;
  FAuto := AAuto;
  BtnCheck.Enabled := False;
  BtnAll.Enabled := False;
  BtnIdent.Enabled := False;
  LblInfo.Caption := _('Đang tra NVD…');
  AuditLog('cve', IfThen(AAuto, 'auto ', '') + IntToStr(Length(Keys)));  {noi18n}
  FTh.Start;
end;

procedure TCvePanel.CheckClick(Sender: TObject);
var
  d: TCveDev;
begin
  d := SelDev;
  if d = nil then
  begin
    Say(_('Chọn một thiết bị (hoặc Thêm… thiết bị).'));
    Exit;
  end;
  if d.EffCpe = '' then
  begin
    if EditDev(d, False) then
      FillDevs
    else
      Exit;
  end;
  StartCheck([d.Key], d.Checked > 0, False);
end;

procedure TCvePanel.AllClick(Sender: TObject);
var
  keys: array of string;
  i: Integer;
begin
  if not FDemo and not ProAllowed(pfCveWatch) then
  begin
    ProLockedDlg(pfCveWatch);
    Exit;
  end;
  keys := nil;
  for i := 0 to FBook.Count - 1 do
    if FBook.Dev(i).EffCpe <> '' then
    begin
      SetLength(keys, Length(keys) + 1);
      keys[High(keys)] := FBook.Dev(i).Key;
    end;
  if Length(keys) = 0 then
  begin
    Say(_('Chưa có thiết bị nào có CPE.'));
    Exit;
  end;
  StartCheck(keys, False, False);
end;

procedure TCvePanel.TimerTick(Sender: TObject);
var
  i, k: Integer;
  src, dst: TCveDev;
  nk: TStringList;
  al, a1: TAlertArray;
begin
  { chọn sẵn thiết bị đầu khi bảng đã có handle (đặt Selected trong constructor bị mất trên GTK) }
  if not FSelInit and LvDev.HandleAllocated and IsVisible then
  begin
    FSelInit := True;
    if (LvDev.Selected = nil) and (LvDev.Items.Count > 0) then
    begin
      LvDev.Items[0].Selected := True;
      LvDev.ItemFocused := LvDev.Items[0];
      FillCves;
    end;
  end;
  if FTh <> nil then
  begin
    if not FTh.Finished then
    begin
      if (FTh.IdentIp = '') and (FTh.Total > 1) then
        LblInfo.Caption := Format(_('Đang tra NVD… %d/%d (NVD giới hạn lượt – chờ giữa các thiết bị)'), [FTh.Done, FTh.Total]);
      Exit;
    end;
    BtnCheck.Enabled := True;
    BtnAll.Enabled := True;
    BtnIdent.Enabled := True;
    if FTh.IdentIp <> '' then
    begin
      dst := FBook.Find(FIdentKey);
      if (dst <> nil) and FTh.Ok then
      begin
        if MessageDlg(Format(_('Đề xuất cho %s:'), [dst.Title]) + LineEnding + BuildCpe(FTh.Part, FTh.Vendor, FTh.Product, FTh.Version) +
          LineEnding + LineEnding + FTh.Ev + LineEnding + LineEnding + _('Dùng đề xuất này? (sửa lại được bằng Sửa…)'),
          mtConfirmation, [mbYes, mbNo], 0) = mrYes then
        begin
          dst.Part := FTh.Part;
          dst.Vendor := FTh.Vendor;
          dst.Product := FTh.Product;
          dst.Version := FTh.Version;
          dst.Cpe := '';
          dst.Source := FTh.Src;
          dst.Evidence := FTh.Ev;
          dst.Checked := 0;
          dst.Items := nil;
          SaveBook;
        end;
      end
      else if dst <> nil then
      begin
        dst.Evidence := FTh.Ev;
        MessageDlg(FTh.Err + IfThen(FTh.Ev <> '', LineEnding + LineEnding + FTh.Ev, ''), mtInformation, [mbOK], 0);
      end;
      FreeAndNil(FTh);
      FillDevs;
      FillCves;
      Exit;
    end;
    nk := TStringList.Create;
    al := nil;
    try
      for i := 0 to FTh.Devs.Count - 1 do
      begin
        src := TCveDev(FTh.Devs[i]);
        dst := FBook.Find(src.Key);
        if dst = nil then
          Continue;
        dst.Items := src.Items;
        dst.Total := src.Total;
        dst.Checked := src.Checked;
        dst.Err := src.Err;
        dst.KevKnown := src.KevKnown;
        nk.Clear;
        for k := 0 to FTh.NewKev.Count - 1 do
          if FTh.NewKev.Names[k] = src.Key then
            nk.Add(FTh.NewKev.ValueFromIndex[k]);
        if nk.Count > 0 then
        begin
          a1 := CveAlertsFor(dst, nk);
          for k := 0 to High(a1) do
          begin
            SetLength(al, Length(al) + 1);
            al[High(al)] := a1[k];
          end;
        end;
      end;
      if FAuto then
        FBook.LastAuto := Now;
      SaveBook;
      if FTh.Errs.Count > 0 then
        Say(FTh.Errs[0]);
    finally
      nk.Free;
      FreeAndNil(FTh);
    end;
    FillDevs;
    FillCves;
    if (Length(al) > 0) and Assigned(OnAlerts) then
      OnAlerts(al, _('Lỗ hổng đã công bố'));
    Exit;
  end;
  { tự kiểm tra hằng ngày (PRO) }
  if FDemo or (GetTickCount64 < FNextAuto) then
    Exit;
  FNextAuto := GetTickCount64 + 10 * 60 * 1000;
  if FBook.Auto and ProAllowed(pfCveWatch) and (Now - FBook.LastAuto >= 1) and (FBook.Count > 0) then
  begin
    FBook.LastAuto := Now;   // ghi trước – lỗi mạng không làm thử lại liên tục
    SaveBook;
    AllClick(nil);
    FAuto := True;
  end;
end;

function TCvePanel.EditDev(D: TCveDev; IsNew: Boolean): Boolean;
const
  PARTS: array[0..2] of string = ('h', 'o', 'a');  {noi18n}
var
  f: TKitDlg;
  cInv, cPart: TTnkCombo;
  eName, eIp, eV, eP, eVer, eCpe: TEdit;
  keys: TStringList;
  i: Integer;
  k: TKnown;
  cpe, pt, v, p, ver: string;
begin
  Result := False;
  keys := TStringList.Create;
  f := TKitDlg.Make(Self, IfThen(IsNew, _('Thêm thiết bị để đối chiếu lỗ hổng'), _('Sửa thông tin thiết bị')), 620);
  try
    cInv := nil;
    if IsNew then
    begin
      keys.Add('');
      for i := 0 to Store.KnownCount - 1 do
        keys.Add(Store.KnownAt(i).Key);
      cInv := f.Combo(_('Từ Kho thiết bị'), [_('(nhập tay)')], 0);
      for i := 0 to Store.KnownCount - 1 do
      begin
        k := Store.KnownAt(i);
        cInv.Items.Add(IfThen(k.Name <> '', k.Name, IfThen(k.LastName <> '', k.LastName, k.LastVendor)) + ' – ' + k.LastIp);
        if (D.Key <> '') and (k.Key = D.Key) then
          cInv.ItemIndex := i + 1;
      end;
    end;
    eName := f.Edit(_('Tên'), _('VD Router tầng 1'), D.Name);
    eIp := f.Edit(_('Địa chỉ IP'), '192.168.1.1', D.Ip);  {noi18n}
    cPart := f.Combo(_('Loại'), [_('Phần cứng (h)'), _('Hệ điều hành / firmware (o)'), _('Ứng dụng (a)')], 0);
    for i := 0 to High(PARTS) do
      if PARTS[i] = D.Part then
        cPart.ItemIndex := i;
    eV := f.Edit(_('Hãng (vendor)'), _('VD tp-link, cisco, mikrotik'), D.Vendor);
    eP := f.Edit(_('Sản phẩm / model'), _('VD archer_c6_firmware, routeros'), D.Product);
    eVer := f.Edit(_('Phiên bản firmware'), _('VD 1.2.3 (để trống = mọi phiên bản)'), D.Version);
    eCpe := f.Edit(_('Tên CPE (tuỳ chọn)'), 'cpe:2.3:o:hãng:sản_phẩm:phiên_bản:*:*:*:*:*:*:*', D.Cpe);  {noi18n}
    f.Lbl(_('Để trống ô CPE: tNetKit dựng từ các ô trên. Tên hãng / sản phẩm phải theo từ điển CPE của NVD (tra ở nvd.nist.gov › Products › CPE Search) – sai tên thì NVD không trả kết quả.') + ' ' +
      _('Firmware thiết bị mạng thường là loại "o" với tên <model>_firmware.'), True);
    if not f.Run(_('Lưu'), 'save') then
      Exit;
    cpe := Trim(eCpe.Text);
    if (cpe <> '') and not ValidCpe(cpe) then
    begin
      MessageDlg(_('Tên CPE không hợp lệ (dạng cpe:2.3:h|o|a:hãng:sản phẩm:phiên bản:…).'), mtWarning, [mbOK], 0);
      Exit;
    end;
    if (cpe = '') and ((Trim(eV.Text) = '') or (Trim(eP.Text) = '')) then
    begin
      MessageDlg(_('Cần hãng và sản phẩm (hoặc tên CPE).'), mtWarning, [mbOK], 0);
      Exit;
    end;
    if IsNew and (cInv <> nil) and (cInv.ItemIndex > 0) then
    begin
      k := Store.FindKnown(keys[cInv.ItemIndex]);
      if k <> nil then
      begin
        D.Key := k.Key;
        if Trim(eIp.Text) = '' then
          eIp.Text := k.LastIp;
        if Trim(eName.Text) = '' then
          eName.Text := IfThen(k.Name <> '', k.Name, k.LastName);
      end;
    end;
    if D.Key = '' then
      D.Key := IfThen(Trim(eIp.Text) <> '', 'ip:' + Trim(eIp.Text), 'cpe:' + IntToStr(Random(MaxInt)));  {noi18n}
    D.Name := Trim(eName.Text);
    D.Ip := Trim(eIp.Text);
    if cpe <> '' then
    begin
      D.Cpe := cpe;
      if ParseCpe(cpe, pt, v, p, ver) then
      begin
        D.Part := pt;
        D.Vendor := v;
        D.Product := p;
        D.Version := ver;
      end;
    end
    else
    begin
      D.Cpe := '';
      D.Part := PARTS[Max(0, cPart.ItemIndex)];
      D.Vendor := Trim(eV.Text);
      D.Product := Trim(eP.Text);
      D.Version := Trim(eVer.Text);
    end;
    if D.Source = '' then
      D.Source := 'manual';  {noi18n}
    D.Checked := 0;
    D.Items := nil;
    D.Err := '';
    Result := True;
  finally
    f.Free;
    keys.Free;
  end;
end;

procedure TCvePanel.AddClick(Sender: TObject);
var
  d: TCveDev;
begin
  d := TCveDev.Create;
  d.Part := 'o';
  if not EditDev(d, True) then
  begin
    d.Free;
    Exit;
  end;
  if FBook.Find(d.Key) <> nil then
  begin
    FSel := nil;
    FBook.Remove(FBook.Find(d.Key));
  end;
  FBook.Devs.Add(d);
  FSel := d;
  SaveBook;
  FillDevs;
  LvDev.Items[LvDev.Items.Count - 1].Selected := True;
  FillCves;
end;

procedure TCvePanel.EditClick(Sender: TObject);
var
  d: TCveDev;
begin
  d := SelDev;
  if d = nil then
  begin
    AddClick(nil);
    Exit;
  end;
  if EditDev(d, False) then
  begin
    SaveBook;
    FillDevs;
    FillCves;
  end;
end;

procedure TCvePanel.IdentClick(Sender: TObject);
var
  d: TCveDev;
begin
  d := SelDev;
  if (d = nil) or (d.Ip = '') then
  begin
    Say(_('Chọn thiết bị có địa chỉ IP (hoặc Thêm… thiết bị).'));
    Exit;
  end;
  if (FTh <> nil) or FDemo then
    Exit;
  FIdentKey := d.Key;
  FTh := TCveThread.Create;
  FTh.IdentIp := d.Ip;
  BtnCheck.Enabled := False;
  BtnAll.Enabled := False;
  BtnIdent.Enabled := False;
  LblInfo.Caption := Format(_('Đang nhận diện %s (SNMP, UPnP, SSH, HTTP)…'), [d.Ip]);
  FTh.Start;
end;

procedure TCvePanel.DelClick(Sender: TObject);
var
  d: TCveDev;
begin
  d := SelDev;
  if d = nil then
    Exit;
  if MessageDlg(Format(_('Bỏ %s khỏi danh sách đối chiếu lỗ hổng?'), [d.Title]), mtConfirmation, [mbYes, mbNo], 0) <> mrYes then
    Exit;
  if FSel = d then
    FSel := nil;
  FBook.Remove(d);
  SaveBook;
  FillDevs;
  FillCves;
end;

procedure TCvePanel.CfgClick(Sender: TObject);
var
  f: TKitDlg;
  eKey: TEdit;
  sDays: TTnkSpin;
  kAuto: TCheckBox;
begin
  f := TKitDlg.Make(Self, _('Cài đặt đối chiếu lỗ hổng'), 600);
  try
    eKey := f.Edit(_('Khoá API NVD'), IfThen(FBook.ApiKeyEnc <> '', _('đã lưu – để trống giữ nguyên'), _('tuỳ chọn')), '');
    eKey.PasswordChar := '*';
    f.Lbl(_('Không có khoá: NVD cho 5 yêu cầu mỗi 30 giây (tNetKit tự chờ 6 giây giữa các yêu cầu).') + ' ' +
      _('Có khoá (miễn phí, đăng ký ở nvd.nist.gov › Developers): 50 yêu cầu mỗi 30 giây. Khoá lưu cục bộ trên máy này, không ghi vào nhật ký.'), True);
    sDays := f.Spin(_('Nhớ đệm kết quả (ngày)'), 1, 90, FBook.CacheDays);
    kAuto := f.Chk(_('Tự kiểm tra hằng ngày & báo CVE KEV mới') + ProSuffix, FBook.Auto);
    f.Lbl(_('Danh mục CISA KEV tải lại mỗi ngày; thiết bị có lỗ hổng mới được CISA xác nhận đang bị khai thác sẽ được báo qua kênh cảnh báo.'), True);
    if not f.Run(_('Lưu'), 'save') then
      Exit;
    if Trim(eKey.Text) <> '' then
      FBook.SetApiKey(Trim(eKey.Text));
    FBook.CacheDays := sDays.Value;
    if kAuto.Checked and not FBook.Auto and not FDemo and not ProAllowed(pfCveWatch) then
    begin
      ProLockedDlg(pfCveWatch);
      kAuto.Checked := False;
    end;
    FBook.Auto := kAuto.Checked;
    SaveBook;
    AuditLog('cve', 'settings auto=' + BoolToStr(FBook.Auto, True));  {noi18n}
    FillDevs;
  finally
    f.Free;
  end;
end;

procedure TCvePanel.CopyClick(Sender: TObject);
var
  d: TCveDev;
begin
  d := SelDev;
  if d <> nil then
    Clipboard.AsText := CveDevText(d, 200)
  else
    Clipboard.AsText := CveBookText(FBook);
  Say(_('Đã sao chép kết quả.'));
end;

procedure TCvePanel.ShowDevice(const Key, Ip, AName, Vendor: string);
var
  d: TCveDev;
  i: Integer;
begin
  d := FBook.Find(Key);
  if (d = nil) and (Ip <> '') then
    d := FBook.Find(Ip);
  if d <> nil then
  begin
    for i := 0 to LvDev.Items.Count - 1 do
      if LvDev.Items[i].Data = Pointer(d) then
      begin
        FSel := d;
        LvDev.Items[i].Selected := True;
        LvDev.Items[i].MakeVisible(False);
      end;
    FillCves;
    Exit;
  end;
  d := TCveDev.Create;
  d.Key := Key;
  d.Ip := Ip;
  d.Name := AName;
  d.Part := 'o';
  d.Vendor := NvdVendorOf(Vendor);
  if not EditDev(d, True) then
  begin
    d.Free;
    Exit;
  end;
  if FBook.Find(d.Key) <> nil then
  begin
    FSel := nil;
    FBook.Remove(FBook.Find(d.Key));
  end;
  FBook.Devs.Add(d);
  FSel := d;
  SaveBook;
  FillDevs;
  LvDev.Items[LvDev.Items.Count - 1].Selected := True;
  FillCves;
end;

end.
