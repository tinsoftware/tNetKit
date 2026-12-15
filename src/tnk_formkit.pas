{ tNetKit – khung hộp thoại nhập liệu dùng chung (theo mẫu tGKIT: thanh đầu · nội dung cuộn · chân cố định, cao tối đa 85%
  màn hình). Dùng cho các hộp nhỏ: thêm mục hạn dùng, thêm máy in / UPS, cài máy nhận cấu hình…
  Cách dùng: f := TKitDlg.Make(Owner, Tiêu đề, Rộng); f.Head(…); e := f.Edit(…); …; if f.Run(_('Lưu'), 'save') then … }
unit tnk_formkit;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, ExtCtrls, Math, tnk_ui, tnk_combo, tnk_field;

type
  TKitValidate = function(out Err: string): Boolean of object;

  TKitDlg = class(TForm)
  private
    procedure OkClick(Sender: TObject);
    procedure CancelClick(Sender: TObject);
  public
    Hd: TTnkHeader;
    Ft: TPanel;
    Box: TScrollBox;
    W, Y: Integer;
    OnValidate: TKitValidate;
    class function Make(AOwner: TComponent; const Title: string; AW: Integer = 600): TKitDlg;
    { nhãn / đoạn chữ cả bề ngang (Bold = tiêu đề nhóm) }
    function Lbl(const Txt: string; Muted: Boolean = False; Bold: Boolean = False): TLabel;
    { hàng "nhãn | ô" – nhãn rộng LW bên trái }
    function Edit(const Cap, AHint: string; const Val: string = ''; LW: Integer = 170): TEdit;
    function Combo(const Cap: string; const Items: array of string; Index: Integer = 0; LW: Integer = 170): TTnkCombo;
    function Spin(const Cap: string; AMin, AMax, Val: Integer; LW: Integer = 170): TTnkSpin;
    function Chk(const Cap: string; Val: Boolean): TCheckBox;
    function Memo(const Cap: string; AH: Integer; const Val: string = ''): TMemo;
    { hiện hộp thoại; True khi bấm nút chính (và OnValidate đồng ý) }
    function Run(const OkCap, OkIcon: string): Boolean;
  end;

implementation

uses
  tnk_i18n, tnk_brand, tnk_dialogs, Dialogs;

class function TKitDlg.Make(AOwner: TComponent; const Title: string; AW: Integer): TKitDlg;
begin
  Result := TKitDlg.CreateNew(AOwner, 1);
  Result.Caption := Title;
  Result.BorderStyle := bsDialog;
  Result.Position := poOwnerFormCenter;
  Result.Font.Name := UIFontBody;
  Result.Font.Size := FS(9);
  Result.Color := clWhite;
  Result.W := S(AW);
  Result.ClientWidth := Result.W;
  Result.Hd := TTnkHeader.Create(Result);
  Result.Hd.Parent := Result;
  Result.Hd.Align := alTop;
  Result.Hd.Height := S(60);
  Result.Hd.SubTitle := Title;
  Result.Ft := MakeFooter(Result, Result.W);
  Result.Box := TScrollBox.Create(Result);
  Result.Box.Parent := Result;
  Result.Box.Align := alClient;
  Result.Box.BorderStyle := bsNone;
  Result.Box.Color := clWhite;
  Result.Box.HorzScrollBar.Visible := False;
  Result.Box.VertScrollBar.Tracking := True;
  Result.Box.VertScrollBar.Increment := S(24);
  Result.Y := S(14);
end;

function TKitDlg.Lbl(const Txt: string; Muted: Boolean; Bold: Boolean): TLabel;
begin
  Result := TLabel.Create(Self);
  Result.Parent := Box;
  Result.AutoSize := False;
  Result.WordWrap := True;
  Result.ShowAccelChar := False;
  if Muted then
    Result.Font.Color := ClrMuted
  else
    Result.Font.Color := ClrInk;
  if Bold then
  begin
    Result.Font.Style := [fsBold];
    Result.Font.Name := UIFontHead;
    Inc(Y, S(6));
  end;
  Result.Caption := Txt;
  Result.SetBounds(S(24), Y, W - S(60), WrapH(Txt, Result.Font, W - S(60)) + S(2));
  Inc(Y, Result.Height + S(6));
end;

function RowLabel(D: TKitDlg; const Cap: string; LW: Integer): TLabel;
begin
  Result := TLabel.Create(D);
  Result.Parent := D.Box;
  Result.Caption := Cap;
  Result.ShowAccelChar := False;
  Result.Font.Color := ClrInk;
  Result.SetBounds(S(24), D.Y + S(5), S(LW) - S(8), S(22));
end;

function TKitDlg.Edit(const Cap, AHint: string; const Val: string; LW: Integer): TEdit;
begin
  RowLabel(Self, Cap, LW);
  Result := TEdit.Create(Self);
  Result.Parent := Box;
  Result.TextHint := AHint;
  Result.Text := Val;
  Result.SetBounds(S(24) + S(LW), Y, W - S(60) - S(LW), S(28));
  Inc(Y, S(36));
end;

function TKitDlg.Combo(const Cap: string; const Items: array of string; Index: Integer; LW: Integer): TTnkCombo;
var
  i: Integer;
begin
  RowLabel(Self, Cap, LW);
  Result := TTnkCombo.Create(Self);
  Result.Parent := Box;
  Result.Style := csDropDownList;
  for i := 0 to High(Items) do
    Result.Items.Add(Items[i]);
  Result.ItemIndex := EnsureRange(Index, -1, High(Items));
  Result.SetBounds(S(24) + S(LW), Y, Min(S(320), W - S(60) - S(LW)), S(28));
  Inc(Y, S(36));
end;

function TKitDlg.Spin(const Cap: string; AMin, AMax, Val: Integer; LW: Integer): TTnkSpin;
begin
  RowLabel(Self, Cap, LW);
  Result := TTnkSpin.Create(Self);
  Result.Parent := Box;
  Result.MinValue := AMin;
  Result.MaxValue := AMax;
  Result.Value := Val;
  Result.SetBounds(S(24) + S(LW), Y, S(130), S(28));
  Inc(Y, S(36));
end;

function TKitDlg.Chk(const Cap: string; Val: Boolean): TCheckBox;
begin
  Result := TCheckBox.Create(Self);
  Result.Parent := Box;
  Result.Caption := Cap;
  Result.Checked := Val;
  Result.SetBounds(S(24), Y + S(3), W - S(60), S(24));
  Inc(Y, S(32));
end;

function TKitDlg.Memo(const Cap: string; AH: Integer; const Val: string): TMemo;
begin
  if Cap <> '' then
    Lbl(Cap, True);
  Result := TMemo.Create(Self);
  Result.Parent := Box;
  Result.ScrollBars := ssAutoBoth;
  Result.WordWrap := False;
  Result.Text := Val;
  Result.SetBounds(S(24), Y, W - S(60), AH);
  Inc(Y, AH + S(8));
end;

procedure TKitDlg.OkClick(Sender: TObject);
var
  err: string;
begin
  if Assigned(OnValidate) and not OnValidate(err) then
  begin
    MessageDlg(AppName, err, mtWarning, [mbOK], 0);
    Exit;
  end;
  ModalResult := mrOk;
end;

procedure TKitDlg.CancelClick(Sender: TObject);
begin
  ModalResult := mrCancel;
end;

function TKitDlg.Run(const OkCap, OkIcon: string): Boolean;
var
  b: TTnkButton;
  maxH: Integer;
begin
  with TPanel.Create(Self) do
  begin
    Parent := Box;
    BevelOuter := bvNone;
    ParentColor := True;
    SetBounds(0, Y, S(10), S(10));
  end;
  maxH := Round(Screen.WorkAreaHeight * 0.85);
  ClientHeight := Min(Y + S(10) + Hd.Height + Ft.Height, maxH);
  DlgButton(Self, Ft, _('Hủy'), '', bkLight, S(24), @CancelClick);
  b := DlgButton(Self, Ft, OkCap, OkIcon, bkPrimary, 0, @OkClick);
  b.Upper := True;
  b.FitWidth;
  b.Left := W - S(24) - b.Width;
  b.Tag := 1;
  Result := ShowModal = mrOk;
end;

end.
