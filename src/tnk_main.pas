{ tNetKit – cửa sổ chính (giao diện dựng bằng code theo tGKIT – docs/tGKIT.md).
  Thanh đầu (logo · Ngôn ngữ · Cỡ chữ · Hướng dẫn · Giới thiệu · Cài đặt) → thanh quét (dải · cổng · QUÉT · Xuất) →
  hàng thẻ: Quét mạng · Kho thiết bị · Công cụ · Lịch sử · Cài đặt → thanh trạng thái (tiến độ · ô giới thiệu app tinsoftware).
  Luồng nền (TScanner, ping, quét cổng, kiểm tra bản mới) không gọi ngược vào giao diện: đồng hồ 300 ms hỏi Version rồi vẽ lại. }
unit tnk_main;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, StdCtrls, ExtCtrls, ComCtrls, Menus, LCLType, LCLIntf,
  Clipbrd, Math, StrUtils, Process, tnk_expiry, tnk_field, tnk_ui, tnk_combo, tnk_menu, tnk_subnav, tnk_promo, tnk_brand,
  tnk_i18n, tnk_sys, tnk_net, tnk_sock, tnk_ports, tnk_scan, tnk_model, tnk_oui, tnk_update, tnk_guideform,
  tnk_dialogs, tnk_types, tnk_watch, tnk_monitor, tnk_jobs, tnk_topo, tnk_secaudit, tnk_panels, tnk_mcp, tnk_serve,
  tnk_netmap, tnk_mapview, tnk_exportform, tnk_report, tnk_admin, tnk_hostview, tnk_powerview, tnk_netview, tnk_logview, tnk_lqview, tnk_expview, tnk_healthview, tnk_cfgview, tnk_rogueview, tnk_flowview, tnk_bwview, tnk_mailview, tnk_ntpview, tnk_speedview, tnk_cveview, tnk_swview, tnk_ipamview, tnk_labels, tnk_labelform, tnk_swports, tnk_invview,
  tnk_license, tnk_pro, tnk_proform, tnk_devinfo, tnk_tfaui, tkit_link, tnk_kitlink, tnk_refview, tnk_mcpclients, tnk_power, tnk_startup, tkit_browser,
  tnk_services, tnk_uistate;

type
  { TUpdTask – kiểm tra / tải bản mới }
  TUpdTask = class(TThread)
  public
    Download, Manual, Ok: Boolean;
    Info: TUpdateInfo;
    Zip, Err: string;
    constructor Create(ADownload, AManual: Boolean; const AInfo: TUpdateInfo);
  protected
    procedure Execute; override;
  end;

  { TToolTask – việc của thẻ Công cụ (ping liên tục / quét cổng một máy), ghi từng dòng kết quả }
  TToolKind = (tkPing, tkPorts);
  TToolTask = class(TThread)
  private
    FLock: TRTLCriticalSection;
    FLines: TStringList;
  public
    Kind: TToolKind;
    Host: string;
    Ports: TPortArray;
    Count: Integer;          // ping: số lần (0 = liên tục)
    Banners: Boolean;
    Stop: Boolean;
    constructor Create(AKind: TToolKind; const AHost: string);
    destructor Destroy; override;
    procedure Emit(const S: string);
    { lấy các dòng mới (xóa khỏi hàng chờ) }
    function Take: string;
  protected
    procedure Execute; override;
  end;

  { TMainForm }
  TMainForm = class(TForm)
  private
    { ===== TRƯỜNG GIAO DIỆN: mọi trường trỏ tới component do BuildUI tạo – CHỈ khai báo ở giữa FUiFirst và FUiLast,
      và CHỈ kiểu lớp TComponent (hoặc mảng tĩnh của chúng). Không string / mảng động / số / record / interface / đối tượng
      không phải component ở đây. DestroyUi (đổi ngôn ngữ / cỡ chữ) chỉ quét từ @FUiFirst tới @FUiLast và gán nil ô
      nào trỏ vào component vừa huỷ; CheckUiFields (chạy thử) kiểm tra mọi ô là nil hoặc TComponent hợp lệ. ===== }
    FUiFirst: Pointer;
    Header: TTnkHeader;
    HdrBar: TPanel;
    BtnVer, BtnLang, BtnZoom, BtnHelp, BtnAbout, BtnSettings, BtnAdmin: TTnkButton;   // BtnVer = nút phiên bản cố định (tGKIT mục 5)
    FKitMove, FKitAbout: array[0..High(KIT_APPS)] of TTnkButton;   // Ứng dụng liên kết: Di chuyển… (chỉ khi đã có) & Giới thiệu
    LblInstDir: TLabel;   // Cài đặt › Bản quyền & cập nhật › Thư mục cài
    LangMenu, ZoomMenu, ScanMenu, NetsMenu: TTnkPopup;
    ScanBar: TPanel;
    LblTarget, LblPorts, LblMode: TLabel;
    CTarget, CPorts, CMode: TTnkCombo;
    BtnScan, BtnExport, BtnIfaces, BtnLocalNets, BtnNet24: TTnkButton;
    TabBar: TTabBar;
    Pages: TPageControl;
    TsScan, TsDevices, TsMap, TsMonitor, TsAudit, TsHost, TsTools, TsHistory, TsSettings: TTabSheet;
    MapPanel: TMapPanel;
    MonPanel: TMonitorPanel;
    MonNav: TTnkSubNav;
    ExpPanel: TExpiryPanel;
    LogPanel: TDevLogPanel;
    LqPanel: TLineQualPanel;
    SwPanel: TSwitchPanel;
    IpamPanel: TIpamPanel;
    HealthPanel: THealthPanel;
    CfgPanel: TCfgPanel;   // Kho thiết bị › Sao lưu cấu hình
    FlowPanel: TFlowPanel;
    DevNav: TTnkSubNav;
    InvPanel: TEndpointPanel;
    AuditPanel: TAuditPanel;
    AudNav: TTnkSubNav;
    RoguePanel: TRoguePanel;
    SpeedPanel: TSpeedPanel;   // Giám sát › Tốc độ Internet
    CvePanel: TCvePanel;       // Bảo mật › Lỗ hổng đã công bố
    HostPanel: THostPanel;
    NetSum: TNetSumPanel;
    BtnNetSum: TTnkButton;
    SpNetSum: TSplitter;
    ToolX: TToolPages;
    RefPanel: TRefPanel;   // Công cụ › Tra cứu
    BwPanel: TBwPanel;     // Công cụ › Đo tốc độ LAN
    MailPanel: TMailPanel; // Công cụ › Email tên miền
    NtpPanel: TNtpPanel;   // Công cụ › Lệch giờ & NTP
    // cài đặt cảnh báo, lịch quét, AI
    XAlertOn, XAlertNew, XAlertArp, XAlertPorts, XAlertGone, XSchedOn, XTrayClose, XMcpScan, XDeep: TCheckBox;
    XNetRecord, XNetAlertNew: TCheckBox;
    SNetAlertMbps, SNetAlertMin: TTnkSpin;
    ETgToken, ETgChat, ESmtpHost, ESmtpUser, ESmtpPass, ESmtpFrom, ESmtpTo, EWebhook, ESchedTarget, ESnmpComm: TEdit;
    SSmtpPort, SSchedEvery, SServePort: TTnkSpin;
    CSmtpSec: TTnkCombo;
    MMcpCfg: TMemo;
    LblToken: TLabel;
    // Quét mạng
    EFilter: TEdit;
    LblCount, LblDiff: TLabel;
    LvScan: TListView;
    ScanNav: TTnkSubNav;
    PgScanRes, PgScanFav: TPanel;
    LvFav: TListView;
    LblFavCount: TLabel;
    DevInfo: TDevInfoPanel;
    BtnDetails, BtnExpand, BtnCollapse, BtnFavCheck: TTnkButton;
    MiFav, MiExpand, MiRescan, MiOpenSmb, MiOpenTfa: TMenuItem;
    KindImages: TImageList;
    // Kho thiết bị
    EDevFilter: TEdit;
    LblDevCount: TLabel;
    LvDev: TListView;
    // Công cụ
    ToolNav: TTnkSubNav;
    EPingHost, EPortHost, EPortList, ESubnet, EWolMac, EWolBcast, EMacLookup: TEdit;
    WolSched: TWolSchedPanel;
    MPing, MPorts, MSubnet, MWol, MMacLookup: TMemo;
    PgMac: TPanel;
    MiWake, MiMacLookup, MiCopyMac: TMenuItem;
    BtnPing, BtnPortScan: TTnkButton;
    XPortBanner: TCheckBox;
    // Lịch sử
    LvHist, LvDiff: TListView;
    LblHist: TLabel;
    // Cài đặt
    SetNav: TTnkSubNav;
    CLang, CZoom: TTnkCombo;
    LblUpd, LblClean, LblPro: TLabel;
    FKitLbl: array[0..High(KIT_APPS)] of TLabel;   // Cài đặt › Ứng dụng liên kết – trạng thái từng app
    FBrowserLbl: TLabel;                           // Ứng dụng liên kết › Trình duyệt (extension tKit tinsoftware – tkit_browser)
    XPromo, XAutoUpd, XAutoInst, XResolve, XNetBios, XBanners, XTrace, XSaveHist, XAllowPublic: TCheckBox;
    SThreads, STimeout, SHistDays: TTnkSpin;
    EProxy, EExtraScope: TEdit;
    // thanh trạng thái
    StatusBar: TPanel;
    LblStatus: TLabel;
    Prog: TTnkUsageBar;
    Promo: TPromoSlot;
    FUiLast: Pointer;
    // ===== hết khối trường giao diện – dưới đây là trạng thái (giữ nguyên khi dựng lại giao diện) =====
    FVerFull, FVerShort, FDlCap: string;   // chữ nút phiên bản đầy đủ / màn hình hẹp; chữ khi đang tải bản mới
    FVerCompact: Boolean;
    MovedTimer: TTimer;
    FNetChoices: TStringList;   // dải ứng với từng mục của NetsMenu (theo Tag)
    FNetSumHidden: Boolean;
    Tray: TTrayIcon;
    FJob: TJobThread;
    FNextSched: TDateTime;
    FJobTarget: string;
    FSends: TList;
    FQuit: Boolean;
    LblMcpCli: array of TLabel;   // Cài đặt › Trợ lý AI: trạng thái từng trợ lý AI (tnk_mcpclients)
    FFavDevs: TDeviceArray;      // dòng trang Yêu thích (bản sao / dựng từ kho)
    FSortCol: Integer;
    FSortDesc: Boolean;
    FExpanded: TStringList;      // IP thiết bị đang mở rộng (dòng con dịch vụ / chia sẻ)
    FRowAct: TStringList;        // thao tác theo chỉ số dòng của LvScan (dòng con)
    FRescan: TScanner;           // quét lại vài địa chỉ ở nền
    FRescanIps: string;
    FHist: THistArray;
    Timer: TTimer;
    // trạng thái
    FScanner: TScanner;
    FDevs: TDeviceArray;
    { thiết bị đã biết (kho thiết bị) trong dải quét nhưng lần này không trả lời – chỉ để hiện (chế độ quét cập nhật),
      không ghi lịch sử / kho / cảnh báo. FLive: bảng đang là lần quét trong phiên (không phải mở từ Lịch sử) }
    FOffline: TDeviceArray;
    FLive: Boolean;
    FOffSure: Boolean;         // đã quét hết dải (không dừng giữa chừng) – máy không trả lời là Offline, chưa thì "Chưa rõ"

    FRoutes: TScanRoutes;      // đường đi dò lúc quét (cùng lần quét với FDevs) – vẽ sơ đồ theo tầng mạng
    FDiff: TDiffArray;
    FNewKeys: TStringList;
    FScanTarget: string;
    FScanWhen: TDateTime;
    FLastVer: Integer;
    FTool: TToolTask;
    FUpd: TUpdTask;
    FUpdInfo: TUpdateInfo;
    FTick: Integer;
    FRelaunch: Boolean;
    FUpdZip, FApplyZip: string;   // gói bản mới đã tải · gói sẽ cài khi đóng app
    FUpdReady: Boolean;           // đã tải xong, chờ lúc rảnh để đếm ngược khởi động lại
    // đổi ngôn ngữ / cỡ chữ áp dụng ngay: dựng lại giao diện trong cùng cửa sổ (RebuildUI), dịch vụ nền chạy tiếp
    FBuilt: Boolean;              // đã dựng giao diện lần đầu (BuildUI lần sau không đặt lại vị trí / kích thước cửa sổ)
    FRebuilding, FReliveQueued: Boolean;
    FReliveSteps: TStringList;    // chạy thử: TNK_RELANG / TNK_REZOOM – mỗi dòng "ngôn ngữ|cỡ chữ"
    FReliveAt: QWord;
    FReliveLog: string;
    procedure QueueRelive;
    procedure ReliveAsync(Data: PtrInt);
    function CanRebuild: Boolean;
    function RebuildUI: Integer;
    procedure DestroyUi;
    function CheckUiFields: string;
    procedure SetTrayCaptions;
    procedure ReliveTestTick;
    procedure ReliveRepaint(Data: PtrInt);
    function MkBtn(AParent: TWinControl; const Cap, AIcon: string; K: TBtnKind; Ev: TNotifyEvent): TTnkButton;
    function MkBar(AParent: TWinControl): TPanel;
    function MkList(AParent: TWinControl; const Cols: array of string; const Widths: array of Integer): TListView;
    function MkMemo(AParent: TWinControl): TMemo;
    function MkLabel(AParent: TWinControl; const Cap: string; X, Y: Integer): TLabel;
    procedure BuildUI;
    procedure BuildScanTab;
    procedure BuildDevicesTab;
    procedure BuildToolsTab;
    procedure BuildHistoryTab;
    procedure BuildSettingsTab;
    procedure LayoutHeader;
    procedure UpdateAdminButton;
    procedure AdminClick(Sender: TObject);
    procedure ToolWatchExpiry(IsDomain: Boolean; const Target: string);
    procedure ExpOpenTool(Kind: TExpKind; const Target: string);
    procedure ScanBarResize(Sender: TObject);
    procedure StatusResize(Sender: TObject);
    procedure FillTargets;
    function PortSpecOfCombo: string;
    procedure SetStatus(const Msg: string);
    // quét
    procedure ScanClick(Sender: TObject);
    procedure StartScan;
    procedure StopScan;
    procedure ScanFinished;
    procedure RebuildOffline;
    procedure ModeChange(Sender: TObject);
    procedure RefreshScanList;
    function FilterMatch(const F: string; const Cells: array of string): Boolean;
    function SelDevice: TDevice;
    procedure ScanDblClick(Sender: TObject);
    procedure ScanCustomDraw(Sender: TCustomListView; Item: TListItem; SubItem: Integer;
      State: TCustomDrawState; var DefaultDraw: Boolean);
    procedure FilterChange(Sender: TObject);
    procedure ScanMenuPopup(Sender: TObject);
    procedure MOpenWeb(Sender: TObject);
    procedure MOpenRdp(Sender: TObject);
    procedure MOpenSsh(Sender: TObject);
    procedure MOpenSmb(Sender: TObject);
    procedure MPortScan(Sender: TObject);
    procedure MPingHost(Sender: TObject);
    procedure MWake(Sender: TObject);
    procedure MFreeIp(Sender: TObject);
    procedure MLabels(Sender: TObject);
    procedure DevLabelsClick(Sender: TObject);
    procedure OpenLabels(const Devs: TLabelDevs; const Checked: array of Boolean; Kind: TLabelKind);
    procedure MRename(Sender: TObject);
    procedure MCopyIp(Sender: TObject);
    procedure MCopyMac(Sender: TObject);
    procedure MCopyRow(Sender: TObject);
    procedure ExportClick(Sender: TObject);
    procedure OpenExport(Fmt: Integer);
    procedure IfacesClick(Sender: TObject);
    function NetNameOf(D: TDevice): string;
    function ActiveScanList: TListView;
    function SelRowAct: string;
    procedure ScanColClick(Sender: TObject; Column: TListColumn);
    procedure ScanSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
    procedure ScanListKey(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure SetExpanded(D: TDevice; On: Boolean);
    procedure ExpandAllClick(Sender: TObject);
    procedure CollapseAllClick(Sender: TObject);
    procedure MToggleExpand(Sender: TObject);
    procedure DevAction(D: TDevice; const Act: string);
    procedure DetailsToggle(Sender: TObject);
    procedure DevInfoClose(Sender: TObject);
    procedure RefreshFavList;
    procedure FavCustomDraw(Sender: TCustomListView; Item: TListItem; SubItem: Integer;
      State: TCustomDrawState; var DefaultDraw: Boolean);
    procedure ScanNavChange(Sender: TObject);
    procedure MFav(Sender: TObject);
    function ScanOptsFromSettings: TScanOptions;
    procedure StartRescan(const Ips: string);
    procedure RescanDone;
    procedure MRescan(Sender: TObject);
    procedure FavCheckClick(Sender: TObject);
    procedure MOpenTfa(Sender: TObject);
    procedure MCopyName(Sender: TObject);
    procedure MCopyAll(Sender: TObject);
    procedure OpenRdpIp(const Ip: string);
    procedure OpenSshIp(const Ip: string);
    procedure OpenSmbPath(const Ip, Share: string);
    procedure LocalNetsClick(Sender: TObject);
    procedure NetPick(Sender: TObject);
    procedure Net24Click(Sender: TObject);
    procedure EditDevice(const Key, Ip, Mac, Vendor, Host: string);
    // kho thiết bị
    procedure RefreshDevices;
    procedure DevDblClick(Sender: TObject);
    procedure DevEditClick(Sender: TObject);
    procedure DevDeleteClick(Sender: TObject);
    procedure DevExportClick(Sender: TObject);
    procedure DevCustomDraw(Sender: TCustomListView; Item: TListItem; SubItem: Integer;
      State: TCustomDrawState; var DefaultDraw: Boolean);
    function GroupList: TStringList;
    // công cụ
    procedure PingClick(Sender: TObject);
    procedure PortToolClick(Sender: TObject);
    procedure SubnetClick(Sender: TObject);
    procedure WolClick(Sender: TObject);
    procedure MacLookupClick(Sender: TObject);
    procedure MacPasteClick(Sender: TObject);
    procedure MacKey(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure MLookupMac(Sender: TObject);
    procedure StopTool;
    // lịch sử
    procedure RefreshHistory;
    procedure HistSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
    procedure HistOpenClick(Sender: TObject);
    procedure HistReportClick(Sender: TObject);
    procedure HistDeleteClick(Sender: TObject);
    procedure HistFolderClick(Sender: TObject);
    // cài đặt
    procedure LoadSettingsUI;
    procedure LoadLangZoomUI;
    procedure SaveSettingsClick(Sender: TObject);
    function WolMacText: string;
    function WolBcastText: string;
    procedure WolLog(const S: string);
    procedure AuditClick(Sender: TObject);
    procedure DataDirClick(Sender: TObject);
    // thanh đầu
    procedure LangClick(Sender: TObject);
    procedure LangPick(Sender: TObject);
    procedure ZoomClick(Sender: TObject);
    procedure ZoomPick(Sender: TObject);
    procedure HelpClick(Sender: TObject);
    procedure AboutClick(Sender: TObject);
    procedure SettingsClick(Sender: TObject);
    procedure UpdClick(Sender: TObject);
    procedure ManualUpdCheck(Sender: TObject);
    procedure StartUpdCheck(Manual: Boolean);
    procedure UpdFinished;
    procedure UpdTick;
    procedure SetUpdButton(const Cap: string);
    procedure RefreshVerBtn;
    procedure BtnVerClick(Sender: TObject);
    procedure LayoutHeaderOnce;
    procedure SInstOpenClick(Sender: TObject);
    procedure SMoveSelfClick(Sender: TObject);
    procedure MovedTick(Sender: TObject);
    procedure StartUpdDownload(Manual: Boolean);
    procedure RestartToUpdate;
    function AutoUpdDue: Boolean;
    procedure SCheckUpdate(Sender: TObject);
    procedure SProActivate(Sender: TObject);
    procedure SBuyClick(Sender: TObject);
    procedure SCleanUpdates(Sender: TObject);
    procedure ShowLeftovers;
    procedure AskRelaunch;
    procedure PromoHide(Sender: TObject);
    procedure PromoShowClick(Sender: TObject);
    procedure PagesChange(Sender: TObject);
    procedure TimerTick(Sender: TObject);
    procedure CheckOpenRequest;
    procedure FormKey(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
    procedure FormDestroy(Sender: TObject);
    procedure LoadDemo;
    procedure DemoMap;
    // 0.2 → 0.6
    procedure BuildMapTab;
    procedure BuildMonitorTab;
    procedure LineQualOpen(Sender: TObject);
    procedure SwApplyMap(Sender: TObject);
    procedure SwChanged(Sender: TObject);
    function IpamDevs(out Target: string): TDeviceArray;
    procedure BuildAuditTab;
    procedure BuildHostTab;
    procedure NetSumToggle(Sender: TObject);
    procedure NetSumClose(Sender: TObject);
    function DevsCopy(out Target: string): TDeviceArray;
    function RoutesCopy: TScanRoutes;
    procedure HandleAlerts(const A: TAlertArray; const Context: string);
    procedure SetupTray;
    procedure TrayShow(Sender: TObject);
    procedure TrayQuit(Sender: TObject);
    procedure SchedTick;
    procedure TestAlertClick(Sender: TObject);
    procedure CopyMcpClick(Sender: TObject);
    procedure McpCliClick(Sender: TObject);
    procedure McpCliRefresh;
    procedure NewTokenClick(Sender: TObject);
    procedure DevImportClick(Sender: TObject);
    procedure MTls(Sender: TObject);
    procedure MTrace(Sender: TObject);
    procedure MMonitor(Sender: TObject);
    procedure AuditStatus(const Msg: string);
    procedure TestSetup;
    { --page <thẻ> [--for <app>]: app tinsoftware khác gọi sang (tKit Link) }
    procedure OpenPageArg;
    procedure GoPage(const pg: string);
    procedure RefApp(const Target: string);
    procedure RefreshKitApps;
    procedure KitActClick(Sender: TObject);
    procedure BrowserConnectClick(Sender: TObject);
    procedure BrowserRemoveClick(Sender: TObject);
    procedure RefreshBrowser;
    procedure TestAsync(Data: PtrInt);
  public
    constructor Create(AOwner: TComponent); override;
  end;

var
  MainForm: TMainForm;

implementation

procedure TnkAfterMove(const OldDir, NewDir: string); forward;

var
  GAfterMoveMsg: string = '';

const
  COL_IP = 1; COL_NAME = 2; COL_HOST = 3; COL_GROUP = 4; COL_MAC = 5; COL_VENDOR = 6; COL_KIND = 7; COL_PORTS = 8;
  COL_USER = 9; COL_NOTE = 10; COL_RTT = 11; COL_NET = 12; COL_SEEN = 13; COL_SWPORT = 14;
  KIND_OFF = Ord(High(TDevKind)) + 1;   // biểu tượng loại thiết bị bản xám (Offline) trong KindImages

{ dung lượng dễ đọc: 512 B · 3,4 MB }
function FmtBytes(N: Int64): string;
begin
  if N < 1024 then
    Result := IntToStr(N) + ' B'  {noi18n}
  else if N < 1024 * 1024 then
    Result := FormatFloat('0.0', N / 1024) + ' KB'  {noi18n}
  else if N < Int64(1024) * 1024 * 1024 then
    Result := FormatFloat('0.0', N / (1024 * 1024)) + ' MB'  {noi18n}
  else
    Result := FormatFloat('0.00', N / (1024 * 1024 * 1024)) + ' GB';  {noi18n}
end;

{ ---------- TUpdTask ---------- }

constructor TUpdTask.Create(ADownload, AManual: Boolean; const AInfo: TUpdateInfo);
begin
  Download := ADownload;
  Manual := AManual;
  Info := AInfo;
  FreeOnTerminate := False;
  inherited Create(False);
end;

procedure TUpdTask.Execute;
begin
  try
    if Download then
      Ok := DownloadUpdate(Info, Zip, Err)
    else
    begin
      Info := CheckForUpdate;
      Ok := Info.Ok;
      Err := Info.Err;
    end;
  except
    on E: Exception do
    begin
      Ok := False;
      Err := E.Message;
    end;
  end;
end;

{ đệm theo số ký tự (không theo byte) – cột tiếng Việt thẳng hàng trong ô chữ đều }
function PadU(const S: string; W: Integer): string;
begin
  Result := S;
  while Length(UTF8Decode(Result)) < W do
    Result := Result + ' ';
end;

{ ---------- TToolTask ---------- }

constructor TToolTask.Create(AKind: TToolKind; const AHost: string);
begin
  Kind := AKind;
  Host := AHost;
  InitCriticalSection(FLock);
  FLines := TStringList.Create;
  FreeOnTerminate := False;
  inherited Create(True);
end;

destructor TToolTask.Destroy;
begin
  Stop := True;
  WaitFor;
  FLines.Free;
  DoneCriticalSection(FLock);
  inherited Destroy;
end;

procedure TToolTask.Emit(const S: string);
begin
  EnterCriticalSection(FLock);
  try
    FLines.Add(S);
  finally
    LeaveCriticalSection(FLock);
  end;
end;

function TToolTask.Take: string;
begin
  EnterCriticalSection(FLock);
  try
    if FLines.Count = 0 then
      Result := ''
    else
    begin
      Result := TrimRight(FLines.Text);
      FLines.Clear;
    end;
  finally
    LeaveCriticalSection(FLock);
  end;
end;

procedure TToolTask.Execute;
var
  ip: TIPv4;
  i, r, ms, ttl, sent, ok, mn, mx, sum: Integer;
  st: TPortStates;
  res: TOpenPorts;
  t0: QWord;
begin
  if not ResolveHost(Host, ip) then
  begin
    Emit(_('Không tìm thấy máy: ') + Host);
    Exit;
  end;
  if Kind = tkPing then
  begin
    Emit(Format(_('Ping %s [%s]'), [Host, IpToStr(ip)]));
    sent := 0;
    ok := 0;
    mn := MaxInt;
    mx := 0;
    sum := 0;
    while not Stop and ((Count = 0) or (sent < Count)) do
    begin
      Inc(sent);
      r := IcmpPing(ip, 1000, ms, ttl);
      if r < 0 then
      begin
        if TcpSweep(ip, DISCOVERY_PORTS, 1000, st, ms, @Stop) then
          r := 1;
        ttl := 0;
      end;
      if r = 1 then
      begin
        Inc(ok);
        mn := Min(mn, ms);
        mx := Max(mx, ms);
        Inc(sum, ms);
        if ttl > 0 then
          Emit(Format(_('Trả lời từ %s: %d ms, TTL=%d'), [IpToStr(ip), ms, ttl]))
        else
          Emit(Format(_('TCP trả lời từ %s: %d ms'), [IpToStr(ip), ms]));
      end
      else
        Emit(_('Hết thời gian chờ.'));
      for i := 1 to 10 do
        if not Stop then
          Sleep(100);
    end;
    Emit(Format(_('Đã gửi %d · nhận %d · mất %d%%'), [sent, ok, IfThen(sent > 0, (sent - ok) * 100 div sent, 0)]));
    if ok > 0 then
      Emit(Format(_('Độ trễ thấp nhất %d ms · cao nhất %d ms · trung bình %d ms'), [mn, mx, sum div ok]));
  end
  else
  begin
    Emit(Format(_('Quét %d cổng TCP trên %s…'), [Length(Ports), IpToStr(ip)]));
    t0 := GetTickCount64;
    res := ScanHostPorts(ip, Ports, 800, Banners, @Stop);
    for i := 0 to High(res) do
      Emit(PadU(IntToStr(res[i].Port) + '/tcp', 10) + PadU(ServiceName(res[i].Port), 12) +
        PadU(ServiceDesc(res[i].Port), 30) + res[i].Banner);
    Emit(Format(_('%d cổng mở · %.1f giây'), [Length(res), (GetTickCount64 - t0) / 1000]));
  end;
end;

{ ---------- dựng giao diện ---------- }

function TMainForm.MkBtn(AParent: TWinControl; const Cap, AIcon: string; K: TBtnKind; Ev: TNotifyEvent): TTnkButton;
begin
  Result := TTnkButton.Create(Self);
  Result.Parent := AParent;
  Result.Kind := K;
  Result.Icon := AIcon;
  Result.Caption := Cap;
  Result.Height := S(34);
  Result.FitWidth;
  Result.OnClick := Ev;
  if (AParent is TPanel) and (AParent.Tag > 0) then
  begin
    Result.SetBounds(AParent.Tag, S(8), Result.Width, S(34));
    AParent.Tag := Result.Left + Result.Width + S(6);
  end;
end;

function TMainForm.MkBar(AParent: TWinControl): TPanel;
begin
  Result := TPanel.Create(Self);
  Result.Parent := AParent;
  Result.Align := alTop;
  Result.Height := S(50);
  Result.BevelOuter := bvNone;
  Result.Color := clWhite;
  Result.Tag := S(10);     // vị trí x của nút kế tiếp (xếp nút từ trái sang)
end;

function TMainForm.MkList(AParent: TWinControl; const Cols: array of string; const Widths: array of Integer): TListView;
var
  i: Integer;
  c: TListColumn;
begin
  Result := TListView.Create(Self);
  Result.Parent := AParent;
  Result.Align := alClient;
  Result.ViewStyle := vsReport;
  Result.ReadOnly := True;
  Result.RowSelect := True;
  Result.HideSelection := False;
  Result.MultiSelect := False;
  Result.BorderStyle := bsNone;
  Result.GridLines := False;
  Result.DoubleBuffered := True;
  for i := 0 to High(Cols) do
  begin
    c := Result.Columns.Add;
    c.Caption := Cols[i];
    c.Width := S(Widths[i]);
  end;
  WrapBox(Result);   // khung bo tròn + tiêu đề cột tự vẽ
end;

function TMainForm.MkMemo(AParent: TWinControl): TMemo;
begin
  Result := TMemo.Create(Self);
  Result.Parent := AParent;
  Result.ReadOnly := True;
  Result.ScrollBars := ssAutoBoth;
  Result.WordWrap := False;
  {$IFDEF WINDOWS}
  Result.Font.Name := 'Consolas';   {noi18n}
  {$ELSE}
  Result.Font.Name := 'DejaVu Sans Mono';   {noi18n}
  {$ENDIF}
  Result.Font.Size := FS(9);
  Result.Color := clWhite;
end;

function TMainForm.MkLabel(AParent: TWinControl; const Cap: string; X, Y: Integer): TLabel;
begin
  Result := TLabel.Create(Self);
  Result.Parent := AParent;
  Result.ShowAccelChar := False;
  Result.Caption := Cap;
  Result.Font.Color := ClrText;
  Result.Left := X;
  Result.Top := Y;
end;

constructor TMainForm.Create(AOwner: TComponent);
begin
  inherited CreateNew(AOwner, 1);
  FNewKeys := TStringList.Create;
  FExpanded := TStringList.Create;
  FExpanded.Sorted := True;
  FExpanded.Duplicates := dupIgnore;
  FRowAct := TStringList.Create;
  FSortCol := COL_IP;
  FNewKeys.Sorted := True;
  FSends := TList.Create;
  Monitors.Load;
  BuildUI;
  LoadSettingsUI;
  RefreshDevices;
  RefreshHistory;
  Timer := TTimer.Create(Self);
  Timer.Interval := 300;
  Timer.OnTimer := @TimerTick;
  Timer.Enabled := True;
  if EnvUtf8('TNK_DEMO') <> '' then
    LoadDemo
  else if Monitors.Count > 0 then
    Monitors.Start;
  MonPanel.RefreshList;
  FNextSched := Now + 1 / (24 * 60);
  SetupTray;
  KitOnMoved := @TnkAfterMove;   // thư mục cài vừa đổi chỗ (Di chuyển…): sửa hẹn giờ nguồn, trợ lý AI, khởi động cùng máy
  MovedTimer := TTimer.Create(Self);   // vừa được Di chuyển… tới đây: xoá thư mục cũ & sửa đường dẫn khi cửa sổ đã hiện
  MovedTimer.Interval := 1500;
  MovedTimer.OnTimer := @MovedTick;
  MovedTimer.Enabled := True;
  RefreshVerBtn;
  TestSetup;
  OpenPageArg;
  FBuilt := True;
  // tự kiểm tra bản mới: TimerTick ~5 giây sau khi mở (AutoUpdDue)
end;

procedure TMainForm.BuildUI;
var
  i: Integer;
  mi: TMenuItem;
begin
  Caption := AppName + ' – ' + _(AppTagline);
  if not FBuilt then   // dựng lại (đổi ngôn ngữ / cỡ chữ): giữ vị trí, kích thước, trạng thái cửa sổ
  begin
    Position := poScreenCenter;
    Width := Min(S(1280), Screen.WorkAreaWidth - S(40));
    Height := Min(S(820), Screen.WorkAreaHeight - S(40));
  end;
  Constraints.MinWidth := S(900);
  Constraints.MinHeight := S(520);
  Font.Name := UIFontBody;
  Font.Size := FS(9);
  Color := ClrBg;
  KeyPreview := True;
  OnKeyDown := @FormKey;
  OnCloseQuery := @FormCloseQuery;
  OnDestroy := @FormDestroy;

  Header := TTnkHeader.Create(Self);
  Header.Parent := Self;
  Header.Align := alTop;
  Header.OnLogoClick := @AboutClick;   // tGKIT mục 5 (Chuẩn tKit 12/2026): bấm logo = Giới thiệu
  Header.Hint := Format(_('Giới thiệu %s'), [AppName]);
  Header.ShowHint := True;
  HdrBar := TPanel.Create(Self);
  HdrBar.Parent := Header;
  HdrBar.Align := alRight;
  HdrBar.BevelOuter := bvNone;
  HdrBar.Color := ClrNavy;
  // thanh đầu đồng bộ tGKIT: nút nền tối chỉ có biểu tượng – Ngôn ngữ · Cỡ chữ · Hướng dẫn · Giới thiệu · Cài đặt
  BtnAdmin := MkBtn(HdrBar, '', 'shield-alert', bkWarn, @AdminClick);
  BtnAdmin.ShowHint := True;
  UpdateAdminButton;
  // nút phiên bản: luôn hiện, đầu dãy nút bên phải – xanh mới nhất · cam có bản mới / đang tải / chờ khởi động lại · đỏ đã cũ
  BtnVer := MkBtn(HdrBar, AppVersion, 'refresh-cw', bkGhost, @BtnVerClick);
  BtnVer.ShowHint := True;
  BtnLang := MkBtn(HdrBar, IfThen(IsVi, 'VI', 'EN'), 'languages', bkGhost, @LangClick);  {noi18n}
  BtnLang.Hint := 'Ngôn ngữ / Language';  {noi18n}
  BtnLang.ShowHint := True;
  BtnZoom := MkBtn(HdrBar, '', 'a-large-small', bkGhost, @ZoomClick);
  BtnZoom.IconOnly := True;
  BtnZoom.Hint := _('Cỡ chữ & giao diện') + ' (' + IntToStr(UiZoom) + '%)';
  BtnZoom.ShowHint := True;
  BtnHelp := MkBtn(HdrBar, '', 'book-open', bkGhost, @HelpClick);
  BtnHelp.IconOnly := True;
  BtnHelp.Hint := _('Hướng dẫn sử dụng tNetKit (F1 – mở đúng mục của thẻ đang xem)');
  BtnHelp.ShowHint := True;
  BtnAbout := MkBtn(HdrBar, '', 'info', bkGhost, @AboutClick);
  BtnAbout.IconOnly := True;
  BtnAbout.Hint := _('Giới thiệu, kiểm tra bản mới, phím tắt');
  BtnAbout.ShowHint := True;
  BtnSettings := MkBtn(HdrBar, '', 'settings-2', bkGhost, @SettingsClick);
  BtnSettings.IconOnly := True;
  BtnSettings.Hint := _('Cài đặt (Ctrl+,)');
  BtnSettings.ShowHint := True;
  LangMenu := TTnkPopup.Create(Self);
  for i := 0 to 2 do
  begin
    mi := TMenuItem.Create(LangMenu);
    case i of
      0: mi.Caption := 'Tiếng Việt';  {noi18n}
      1: mi.Caption := 'English';  {noi18n}
      2: mi.Caption := _('Theo hệ thống');
    end;
    mi.Tag := i;
    mi.RadioItem := True;
    mi.OnClick := @LangPick;
    LangMenu.Items.Add(mi);
  end;
  ZoomMenu := TTnkPopup.Create(Self);
  for i := 0 to High(UI_ZOOMS) do
  begin
    mi := TMenuItem.Create(ZoomMenu);
    mi.Caption := IntToStr(UI_ZOOMS[i]) + '%' + IfThen(UI_ZOOMS[i] = UI_ZOOM_DEFAULT, ' · ' + _('mặc định'), '');
    mi.Tag := UI_ZOOMS[i];
    mi.RadioItem := True;
    mi.Checked := UI_ZOOMS[i] = UiZoom;
    mi.OnClick := @ZoomPick;
    ZoomMenu.Items.Add(mi);
  end;
  LayoutHeader;

  // thanh quét: Dải quét · Cổng · QUÉT · Xuất báo cáo · Card mạng
  ScanBar := TPanel.Create(Self);
  ScanBar.Parent := Self;
  ScanBar.Align := alTop;
  ScanBar.Top := Header.Height;
  ScanBar.Height := S(58);
  ScanBar.BevelOuter := bvNone;
  ScanBar.Color := clWhite;
  LblTarget := MkLabel(ScanBar, _('Dải quét'), S(16), S(20));
  LblTarget.Font.Color := ClrMuted;
  CTarget := TTnkCombo.Create(Self);
  CTarget.Parent := ScanBar;
  CTarget.Style := csDropDown;
  CTarget.DropDownCount := 14;
  CTarget.Hint := _('Dải mạng cần quét: 192.168.1.0/24 · 192.168.1.10-50 · 10.0.0.5 · nhiều dải cách nhau dấu phẩy') + LineEnding +
    _('@local = mọi mạng của máy này, tự theo mạng đang dùng (hợp cho lịch quét)');
  CTarget.ShowHint := True;
  BtnLocalNets := MkBtn(ScanBar, '', 'laptop', bkLight, @LocalNetsClick);
  BtnLocalNets.IconOnly := True;
  BtnLocalNets.Hint := _('Mạng của máy này: chọn một hoặc tất cả mạng các card đang dùng để quét cùng lúc');
  BtnLocalNets.ShowHint := True;
  BtnNet24 := MkBtn(ScanBar, '/24', 'layout-grid', bkLight, @Net24Click);  {noi18n}
  BtnNet24.Hint := _('Đổi từng dải về mạng /24 chứa nó (mặt nạ 255.255.255.0, 254 địa chỉ – xưa gọi là "lớp C"). Ô trống: /24 của từng card mạng');
  BtnNet24.ShowHint := True;
  NetsMenu := TTnkPopup.Create(Self);
  FNetChoices := TStringList.Create;
  LblPorts := MkLabel(ScanBar, _('Cổng'), 0, S(20));
  LblPorts.Font.Color := ClrMuted;
  CPorts := TTnkCombo.Create(Self);
  CPorts.Parent := ScanBar;
  CPorts.Style := csDropDownList;
  CPorts.Items.Add(_('Không quét cổng'));
  CPorts.Items.Add(_('Cổng nhanh (16)'));
  CPorts.Items.Add(_('Cổng phổ biến (64)'));
  CPorts.Items.Add(_('Tất cả 1–65535'));
  CPorts.Hint := _('Quét cổng TCP trên mỗi thiết bị tìm thấy (càng nhiều cổng càng lâu)');
  CPorts.ShowHint := True;
  LblMode := MkLabel(ScanBar, _('Chế độ'), 0, S(20));
  LblMode.Font.Color := ClrMuted;
  CMode := TTnkCombo.Create(Self);
  CMode.Parent := ScanBar;
  CMode.Style := csDropDownList;
  CMode.Items.Add(_('Quét cập nhật'));
  CMode.Items.Add(_('Quét mới'));
  CMode.ItemIndex := IfThen(Store.Settings.ScanMode = SCAN_FRESH, 1, 0);
  CMode.Hint := _('Quét cập nhật: giữ thiết bị đã biết trong dải (kho thiết bị) – máy không trả lời hiện mờ, ghi Offline & lần cuối thấy.') +
    LineEnding + _('Quét mới: xoá kết quả cũ, chỉ hiện thiết bị trả lời lần này.');
  CMode.ShowHint := True;
  CMode.OnChange := @ModeChange;
  BtnScan := MkBtn(ScanBar, _('Quét'), 'radar', bkPrimary, @ScanClick);
  BtnScan.Upper := True;
  BtnScan.Hint := _('Quét dải mạng (F5) – bấm lần nữa để dừng (Esc)');
  BtnScan.ShowHint := True;
  BtnExport := MkBtn(ScanBar, _('Xuất báo cáo'), 'file-down', bkLight, @ExportClick);
  BtnExport.Hint := _('Xuất kết quả quét: báo cáo HTML (in / gửi quản lý), CSV (Excel), JSON');
  BtnExport.ShowHint := True;
  BtnIfaces := MkBtn(ScanBar, '', 'network', bkLight, @IfacesClick);
  BtnIfaces.IconOnly := True;
  BtnIfaces.Hint := _('Card mạng của máy này');
  BtnIfaces.ShowHint := True;
  ScanBar.OnResize := @ScanBarResize;

  // thanh trạng thái (1 dòng): trạng thái · tiến độ | ô giới thiệu app tinsoftware (góc phải)
  StatusBar := TPanel.Create(Self);
  StatusBar.Parent := Self;
  StatusBar.Align := alBottom;
  StatusBar.Height := S(30);
  StatusBar.BevelOuter := bvNone;
  StatusBar.Color := HexToColor('#E2E8F0');
  LblStatus := TLabel.Create(Self);
  LblStatus.Parent := StatusBar;
  LblStatus.ShowAccelChar := False;
  LblStatus.Font.Color := ClrText;
  Prog := TTnkUsageBar.Create(Self);
  Prog.Parent := StatusBar;
  Prog.Color := StatusBar.Color;
  Prog.ClearData('');
  Prog.Visible := False;
  Promo := TPromoSlot.Create(Self);
  Promo.Parent := StatusBar;
  Promo.Lines := 1;
  Promo.OnHideRequest := @PromoHide;
  Promo.Visible := Store.Settings.ShowPromo and Promo.HasApps;
  StatusBar.PopupMenu := TPopupMenu.Create(Self);
  StatusBar.PopupMenu.Items.Add(NewItem(_('Hiện ô giới thiệu app tinsoftware'), 0, False, True, @PromoShowClick, 0, ''));
  StatusBar.OnResize := @StatusResize;

  Pages := TPageControl.Create(Self);
  Pages.Parent := Self;
  Pages.Align := alClient;
  Pages.Font.Size := FS(9);
  Pages.ShowTabs := False;   // hàng thẻ tự vẽ (TTabBar) ở trên
  Pages.OnChange := @PagesChange;
  TabBar := TTabBar.Create(Self, Pages);
  TabBar.Icons := ['radar', 'server', 'map', 'activity', 'shield-check', 'laptop', 'wrench', 'history', 'settings'];
  TabBar.Parent := Self;
  TabBar.Align := alTop;
  TabBar.Top := 10000;
  TabBar.Font.Name := UIFontBody;
  TabBar.Font.Size := FS(10);

  KindImages := MakeImageList(Self, S(16));
  for i := 0 to Ord(High(TDevKind)) do
    AddIconToList(KindImages, KindIcon(TDevKind(i)), 'D');
  // bộ thứ hai, xám nhạt – thiết bị Offline (chỉ số + KIND_OFF)
  for i := 0 to Ord(High(TDevKind)) do
    AddIconToList(KindImages, KindIcon(TDevKind(i)), 'L');

  BuildScanTab;
  BuildDevicesTab;
  BuildMapTab;
  BuildMonitorTab;
  BuildAuditTab;
  BuildHostTab;
  BuildToolsTab;
  BuildHistoryTab;
  BuildSettingsTab;
  Pages.ActivePageIndex := 0;
  FillTargets;
  SetStatus(_('Sẵn sàng. Chọn dải mạng rồi bấm QUÉT (F5).'));
end;

procedure TMainForm.BuildScanTab;
var
  bar, fbar: TPanel;
  mi: TMenuItem;
  x: Integer;

  procedure Item(const Cap: string; Ev: TNotifyEvent);
  begin
    if Cap = '-' then
      mi := NewLine
    else
      mi := NewItem(Cap, 0, False, True, Ev, 0, '');
    ScanMenu.Items.Add(mi);
  end;

  function IconBtn(P: TWinControl; const AIcon, AHint: string; Ev: TNotifyEvent): TTnkButton;
  begin
    Result := MkBtn(P, '', AIcon, bkLight, Ev);
    Result.IconOnly := True;
    Result.Hint := AHint;
    Result.ShowHint := True;
    Result.SetBounds(x, S(8), S(34), S(34));
    Inc(x, S(38));
  end;

begin
  TsScan := Pages.AddTabSheet;
  TsScan.Caption := _('Quét mạng');
  { 2 trang ngang (không chiếm bề ngang bảng): kết quả lần quét · thiết bị Yêu thích (đánh dấu trong kho thiết bị) }
  ScanNav := TTnkSubNav.CreateNav(Self, TsScan, False);
  PgScanRes := ScanNav.AddPage(_('Kết quả quét'), 'radar');
  PgScanFav := ScanNav.AddPage(_('Yêu thích'), 'star');
  ScanNav.SetHint(PgScanFav, _('Thiết bị bạn đánh dấu Yêu thích (chuột phải › Thêm vào Yêu thích): truy cập nhanh, kiểm tra lại khi cần.'));
  ScanNav.OnChange := @ScanNavChange;
  bar := MkBar(PgScanRes);
  BtnNetSum := MkBtn(bar, _('Tổng quan mạng'), 'network', bkLight, @NetSumToggle);
  BtnNetSum.SetBounds(S(14), S(8), BtnNetSum.Width, S(34));
  BtnNetSum.Hint := _('Subnet, router, DHCP, DNS, NAT / CGNAT, tường lửa, VPN, IPv6, dịch vụ – tự hiện sau khi quét.');
  BtnNetSum.ShowHint := True;
  BtnDetails := MkBtn(bar, _('Chi tiết'), 'panel-right', bkLight, @DetailsToggle);
  BtnDetails.SetBounds(BtnNetSum.Left + BtnNetSum.Width + S(6), S(8), BtnDetails.Width, S(34));
  BtnDetails.Hint := _('Khung chi tiết thiết bị đang chọn: trạng thái, hệ điều hành, NetBIOS, kho thiết bị, dịch vụ & thư mục chia sẻ');
  BtnDetails.ShowHint := True;
  EFilter := TEdit.Create(Self);
  EFilter.Parent := bar;
  EFilter.SetBounds(BtnDetails.Left + BtnDetails.Width + S(10), S(11), S(280), S(28));
  EFilter.TextHint := _('Lọc theo IP, tên, MAC, nhà sản xuất, cổng… (Ctrl+F)');
  EFilter.OnChange := @FilterChange;
  x := EFilter.OuterRect.Right + S(8);
  BtnExpand := IconBtn(bar, 'chevrons-up-down', _('Mở rộng tất cả: hiện dịch vụ & thư mục chia sẻ dưới mỗi thiết bị (Ctrl + +)'),
    @ExpandAllClick);
  BtnCollapse := IconBtn(bar, 'chevrons-down-up', _('Thu gọn tất cả (Ctrl + −)'), @CollapseAllClick);
  LblCount := MkLabel(bar, '', x + S(8), S(16));
  LblCount.Font.Name := UIFontHead;
  LblCount.Font.Style := [fsBold];
  LblCount.Font.Color := ClrInk;
  LblDiff := MkLabel(bar, '', LblCount.Left + S(200), S(16));
  LblDiff.Font.Color := HexToColor(HexLive);
  NetSum := TNetSumPanel.CreatePanel(Self, PgScanRes);
  NetSum.Align := alRight;
  NetSum.Width := S(460);
  NetSum.Visible := False;
  NetSum.GetDevs := @DevsCopy;
  NetSum.OnStatus := @AuditStatus;
  NetSum.OnClose := @NetSumClose;
  NetSum.Demo := EnvUtf8('TNK_DEMO') <> '';
  DevInfo := TDevInfoPanel.CreatePanel(Self, PgScanRes);
  DevInfo.Align := alRight;
  DevInfo.Width := S(420);
  DevInfo.Visible := False;
  DevInfo.OnClose := @DevInfoClose;
  DevInfo.OnAction := @DevAction;
  DevInfo.OnStatus := @AuditStatus;
  SpNetSum := TSplitter.Create(Self);
  SpNetSum.Parent := PgScanRes;
  SpNetSum.Align := alRight;
  SpNetSum.Visible := False;
  LvScan := MkList(PgScanRes, ['', _('Địa chỉ IP'), _('Tên'), _('Tên máy'), _('Nhóm NetBIOS'), 'MAC', _('Nhà sản xuất'),
    _('Loại thiết bị'), _('Cổng mở'), _('Người dùng'), _('Ghi chú'), _('Độ trễ'), _('Mạng'), _('Lần cuối thấy'),
    _('Cổng switch')], [30, 120, 150, 150, 110, 140, 170, 130, 190, 100, 160, 80, 0, 130, 0]);
  LvScan.SmallImages := KindImages;
  LvScan.AutoSort := False;
  LvScan.OnDblClick := @ScanDblClick;
  LvScan.OnCustomDrawSubItem := @ScanCustomDraw;
  LvScan.OnColumnClick := @ScanColClick;
  LvScan.OnSelectItem := @ScanSelect;
  LvScan.OnKeyDown := @ScanListKey;
  LvScan.Columns[COL_IP].SortIndicator := siAscending;

  // trang Yêu thích
  fbar := MkBar(PgScanFav);
  BtnFavCheck := MkBtn(fbar, _('Kiểm tra lại'), 'refresh-cw', bkLight, @FavCheckClick);
  BtnFavCheck.SetBounds(S(14), S(8), BtnFavCheck.Width, S(34));
  BtnFavCheck.Hint := _('Quét lại các thiết bị Yêu thích (theo IP gần nhất) – không làm mất kết quả quét đang có');
  BtnFavCheck.ShowHint := True;
  LblFavCount := MkLabel(fbar, '', BtnFavCheck.Left + BtnFavCheck.Width + S(16), S(16));
  LblFavCount.Font.Color := ClrMuted;
  LvFav := MkList(PgScanFav, ['', _('Trạng thái'), _('Tên'), _('IP gần nhất'), 'MAC', _('Nhà sản xuất'), _('Nhóm'),
    _('Ghi chú'), _('Lần cuối thấy')], [30, 120, 190, 120, 140, 170, 120, 200, 130]);
  LvFav.SmallImages := KindImages;
  LvFav.OnDblClick := @ScanDblClick;
  LvFav.OnSelectItem := @ScanSelect;
  LvFav.OnCustomDrawSubItem := @FavCustomDraw;

  ScanMenu := TTnkPopup.Create(Self);
  ScanMenu.OnPopup := @ScanMenuPopup;
  // mở
  Item(_('Mở trang quản trị (web)'), @MOpenWeb);
  Item(_('Remote Desktop (RDP)'), @MOpenRdp);
  Item(_('SSH'), @MOpenSsh);
  Item(_('Mở thư mục chia sẻ (SMB)'), @MOpenSmb);
  MiOpenSmb := mi;
  Item(_('Mở thư mục chia sẻ bằng tFolderAudit'), @MOpenTfa);
  MiOpenTfa := mi;
  Item('-', nil);
  // kiểm tra
  Item(_('Quét lại thiết bị này'), @MRescan);
  MiRescan := mi;
  Item(_('Quét cổng phổ biến…'), @MPortScan);
  Item(_('Ping liên tục…'), @MPingHost);
  Item(_('Dò đường (traceroute)'), @MTrace);
  Item(_('Kiểm tra SSL/TLS'), @MTls);
  Item(_('Tra MAC & nhà sản xuất'), @MLookupMac);
  MiMacLookup := mi;
  Item(_('Bật máy từ xa (Wake-on-LAN)'), @MWake);
  MiWake := mi;
  Item(_('Thêm vào giám sát'), @MMonitor);
  Item(_('Tìm IP trống cạnh thiết bị này'), @MFreeIp);
  Item(_('In nhãn…'), @MLabels);
  Item('-', nil);
  // đánh dấu
  Item(_('Thêm vào Yêu thích'), @MFav);
  MiFav := mi;
  Item(_('Đặt tên & ghi chú… (F2)'), @MRename);
  Item(_('Mở rộng / thu gọn (→ ←)'), @MToggleExpand);
  MiExpand := mi;
  Item('-', nil);
  // sao chép
  Item(_('Sao chép IP'), @MCopyIp);
  Item(_('Sao chép MAC'), @MCopyMac);
  MiCopyMac := mi;
  Item(_('Sao chép tên'), @MCopyName);
  Item(_('Sao chép cả dòng'), @MCopyRow);
  Item(_('Sao chép cả bảng (dán vào Excel)'), @MCopyAll);
  ScanMenu.SetIcons(['globe', 'monitor', 'terminal', 'folder-open', 'folder-search', '',
    'refresh-cw', 'scan-search', 'activity', 'route', 'lock', 'search', 'power', 'bell', 'layout-grid', 'tag', '',
    'star', 'pencil', 'chevrons-up-down', '',
    'copy', 'copy', 'copy', 'copy', 'clipboard-copy']);
  LvScan.PopupMenu := ScanMenu;
  LvFav.PopupMenu := ScanMenu;
end;

procedure TMainForm.BuildDevicesTab;
var
  bar, pg1, pg2, pg3: TPanel;
begin
  TsDevices := Pages.AddTabSheet;
  TsDevices.Caption := _('Kho thiết bị');
  { 2 trang: thiết bị mạng (từ các lần quét) · máy trạm (agent gửi kiểm kê về) }
  DevNav := TTnkSubNav.CreateNav(Self, TsDevices, True);
  pg1 := DevNav.AddPage(_('@trang|Thiết bị mạng'), 'network');
  pg2 := DevNav.AddPage(_('Máy trạm (agent)'), 'laptop');
  DevNav.SetHint(pg1, _('Mọi thiết bị tìm thấy khi quét: đặt tên, nhóm, ghi chú, duyệt thiết bị lạ.'));
  DevNav.SetHint(pg2, _('Kiểm kê máy Windows / Linux trong miền do agent gửi về: phần cứng, phần mềm, bản vá, diệt virus, quản trị viên.'));
  bar := MkBar(pg1);
  EDevFilter := TEdit.Create(Self);
  EDevFilter.Parent := bar;
  EDevFilter.SetBounds(S(14), S(11), S(260), S(28));
  EDevFilter.TextHint := _('Lọc thiết bị…');
  EDevFilter.OnChange := @FilterChange;
  bar.Tag := EDevFilter.OuterRect.Right + S(12);
  MkBtn(bar, _('Đặt tên & ghi chú'), 'pencil', bkLight, @DevEditClick);
  MkBtn(bar, _('Xóa khỏi kho'), 'trash-2', bkLight, @DevDeleteClick);
  MkBtn(bar, _('Xuất CSV'), 'file-down', bkLight, @DevExportClick);
  MkBtn(bar, _('Nhập CSV'), 'upload', bkLight, @DevImportClick);
  MkBtn(bar, _('In nhãn…'), 'tag', bkLight, @DevLabelsClick);
  LblDevCount := MkLabel(bar, '', bar.Tag + S(12), S(16));
  LblDevCount.Font.Color := ClrMuted;
  LvDev := MkList(pg1, ['', _('Tên'), _('IP gần nhất'), 'MAC', _('Nhà sản xuất'), _('Nhóm'), _('Ghi chú'),
    _('Lần đầu thấy'), _('Lần cuối thấy'), _('Trạng thái')], [30, 190, 120, 140, 180, 120, 200, 120, 120, 110]);
  LvDev.SmallImages := KindImages;
  LvDev.OnDblClick := @DevDblClick;
  LvDev.OnCustomDrawSubItem := @DevCustomDraw;
  InvPanel := TEndpointPanel.CreatePanel(Self, pg2);
  InvPanel.OnStatus := @AuditStatus;
  InvPanel.Demo := EnvUtf8('TNK_DEMO') <> '';
  InvPanel.StartIfEnabled;
  pg3 := DevNav.AddPage(_('Switch & cổng'), 'cable');
  DevNav.SetHint(pg3, _('Đọc switch qua SNMP: thiết bị nào cắm cổng nào, cổng truy nhập / nối lên, hàng xóm LLDP.'));
  SwBook := TSwitchBook.Create;
  SwBook.Load(SwitchesFile);
  if (SwBook.Count = 0) and (EnvUtf8('TNK_DEMO') <> '') then
    DemoSwitches(SwBook);
  SwPanel := TSwitchPanel.CreatePanel(Self, pg3, SwBook, EnvUtf8('TNK_DEMO') <> '');
  SwPanel.OnStatus := @AuditStatus;
  SwPanel.OnApplyMap := @SwApplyMap;
  SwPanel.OnChanged := @SwChanged;
  SwPanel.OnAlerts := @HandleAlerts;
  pg3 := DevNav.AddPage(_('Địa chỉ IP'), 'layout-grid');
  DevNav.SetHint(pg3, _('Bảng địa chỉ IP: đang dùng, offline, vùng DHCP, giữ chỗ, trống – tìm IP trống để đặt IP tĩnh.'));
  IpamPanel := TIpamPanel.CreatePanel(Self, pg3, EnvUtf8('TNK_DEMO') <> '');
  IpamPanel.OnStatus := @AuditStatus;
  IpamPanel.GetDevs := @IpamDevs;
  IpamPanel.Recalc;
  pg3 := DevNav.AddPage(_('Sao lưu cấu hình'), 'hard-drive-download');
  DevNav.SetHint(pg3, _('Router / switch / tường lửa tự gửi cấu hình về máy này (TFTP / HTTP): giữ từng phiên bản, xem ai đổi gì, khôi phục khi hỏng.'));
  CfgPanel := TCfgPanel.CreatePanel(Self, pg3, EnvUtf8('TNK_DEMO') <> '');
  CfgPanel.OnStatus := @AuditStatus;
  CfgPanel.OnAlerts := @HandleAlerts;
end;

function TMainForm.IpamDevs(out Target: string): TDeviceArray;
begin
  Target := '';
  Result := FDevs;
end;

procedure TMainForm.SwApplyMap(Sender: TObject);
var
  n: Integer;
begin
  Pages.ActivePage := TsMap;
  n := MapPanel.ApplySwitchPorts(SwBook);
  SetStatus(Format(_('Sơ đồ mạng: nối %d dây theo cổng switch.'), [n]));
end;

procedure TMainForm.SwChanged(Sender: TObject);
begin
  RefreshScanList;
end;

procedure TMainForm.BuildToolsTab;
var
  pg: TPanel;
  bar: TPanel;
  b: TTnkButton;
  m: TMemo;
  x2: Integer;

  function TopBar(P: TWinControl): TPanel;
  begin
    Result := TPanel.Create(Self);
    Result.Parent := P;
    Result.Align := alTop;
    Result.Height := S(52);
    Result.BevelOuter := bvNone;
    Result.Color := clWhite;
  end;

  function Ed(P: TWinControl; const Hint_: string; X, W: Integer): TEdit;
  begin
    Result := TEdit.Create(Self);
    Result.Parent := P;
    Result.SetBounds(X, S(12), W, S(28));
    Result.TextHint := Hint_;
  end;

  function OutBox(P: TWinControl): TMemo;
  var
    box: TPanel;
  begin
    box := TPanel.Create(Self);
    box.Parent := P;
    box.Align := alClient;
    box.BevelOuter := bvNone;
    box.Color := clWhite;
    box.BorderSpacing.Around := S(10);
    Result := MkMemo(box);
    Result.Align := alClient;
  end;

begin
  TsTools := Pages.AddTabSheet;
  TsTools.Caption := _('Công cụ');
  ToolNav := TTnkSubNav.CreateNav(Self, TsTools, True);

  // Ping
  pg := ToolNav.AddPage(_('Ping'), 'activity');
  bar := TopBar(pg);
  EPingHost := Ed(bar, _('Máy hoặc địa chỉ IP, VD 192.168.1.1, google.com'), S(14), S(320));
  b := MkBtn(bar, _('Ping'), 'play', bkPrimary, @PingClick);
  b.Upper := True;
  BtnPing := b;
  b.SetBounds(EPingHost.OuterRect.Right + S(10), S(9), Max(S(110), b.Width), S(34));
  MPing := OutBox(pg);

  // Quét cổng
  pg := ToolNav.AddPage(_('Quét cổng'), 'scan-search');
  bar := TopBar(pg);
  EPortHost := Ed(bar, _('Máy cần quét cổng'), S(14), S(230));
  EPortList := Ed(bar, _('Cổng: common · quick · all · 22,80,443,8000-8100'), EPortHost.OuterRect.Right + S(8), S(250));
  EPortList.Text := 'common';  {noi18n}
  XPortBanner := TCheckBox.Create(Self);
  XPortBanner.Parent := bar;
  XPortBanner.Caption := _('Đọc banner');
  XPortBanner.Checked := True;
  XPortBanner.SetBounds(EPortList.OuterRect.Right + S(12), S(15), S(120), S(24));
  b := MkBtn(bar, _('Quét'), 'play', bkPrimary, @PortToolClick);
  b.Upper := True;
  BtnPortScan := b;
  b.SetBounds(XPortBanner.Left + XPortBanner.Width + S(8), S(9), Max(S(110), b.Width), S(34));
  MPorts := OutBox(pg);

  // Máy tính subnet
  pg := ToolNav.AddPage(_('Máy tính subnet'), 'calculator');
  bar := TopBar(pg);
  ESubnet := Ed(bar, _('VD 192.168.1.10/24 hoặc 10.0.0.1 255.255.0.0'), S(14), S(320));
  ESubnet.Text := '192.168.1.0/24';  {noi18n}
  b := MkBtn(bar, _('Tính'), 'calculator', bkPrimary, @SubnetClick);
  b.Upper := True;
  b.SetBounds(ESubnet.OuterRect.Right + S(10), S(9), Max(S(110), b.Width), S(34));
  MSubnet := OutBox(pg);

  // Wake-on-LAN
  pg := ToolNav.AddPage(_('Wake-on-LAN'), 'power');
  bar := TopBar(pg);
  EWolMac := Ed(bar, 'MAC, VD AA:BB:CC:DD:EE:FF', S(14), S(220));  {noi18n}
  EWolBcast := Ed(bar, _('Broadcast (mặc định 255.255.255.255)'), EWolMac.OuterRect.Right + S(8), S(240));
  b := MkBtn(bar, _('Gửi'), 'power', bkPrimary, @WolClick);
  b.Upper := True;
  b.SetBounds(EWolBcast.OuterRect.Right + S(10), S(9), Max(S(110), b.Width), S(34));
  MWol := OutBox(pg);
  MWol.Lines.Text := _('Máy cần bật phải cắm dây mạng và bật Wake-on-LAN trong BIOS / card mạng.') + LineEnding +
    _('Máy khác mạng (sau router): điền địa chỉ broadcast của mạng đó, VD 192.168.2.255.') + LineEnding +
    _('Máy này đã sẵn sàng nhận Wake-on-LAN chưa: Máy này › Nguồn & đánh thức › Kiểm tra & Wake-on-LAN.');
  WolSched := TWolSchedPanel.CreatePanel(Self, pg, EnvUtf8('TNK_DEMO') = '1');  {noi18n}
  WolSched.GetMac := @WolMacText;
  WolSched.GetBcast := @WolBcastText;
  WolSched.OnLog := @WolLog;

  // Tra MAC (offline – bảng OUI nhúng sẵn)
  pg := ToolNav.AddPage(_('Tra MAC'), 'search');
  PgMac := pg;
  bar := TopBar(pg);
  EMacLookup := Ed(bar, _('MAC, tiền tố OUI hoặc tên hãng – VD B8:27:EB:12:34:56, b827.eb12.3456, hikvision'), S(14), S(420));
  EMacLookup.OnKeyDown := @MacKey;
  b := MkBtn(bar, _('Tra'), 'search', bkPrimary, @MacLookupClick);
  b.Upper := True;
  b.SetBounds(EMacLookup.OuterRect.Right + S(10), S(9), Max(S(110), b.Width), S(34));
  x2 := b.Left + b.Width + S(8);
  b := MkBtn(bar, _('Dán & tra'), 'clipboard-copy', bkLight, @MacPasteClick);
  b.SetBounds(x2, S(9), b.Width, S(34));
  b.Hint := _('Dán cả bảng "arp -a", "ip neigh" hoặc bảng MAC của switch – tra mọi MAC trong đó.');
  b.ShowHint := True;
  MMacLookup := OutBox(pg);
  MMacLookup.Font.Name := UIFontBody;     // phông mono hiển thị dấu tiếng Việt kém
  MMacLookup.WordWrap := True;
  MMacLookup.ScrollBars := ssAutoVertical;
  MMacLookup.Lines.Text := _('Tra nhà sản xuất theo MAC bằng bảng OUI của IEEE nhúng sẵn trong app – không cần Internet, không gửi đi đâu.') + LineEnding +
    _('Nhận nhiều dạng viết (AA:BB:CC:DD:EE:FF, aa-bb-…, aabb.ccdd.eeff, tiền tố AA:BB:CC), cho biết MAC ngẫu nhiên / máy ảo / multicast,') + LineEnding +
    _('và MAC đó có trong lần quét hoặc Kho thiết bị không. Gõ tên hãng (VD hikvision) để tìm mọi thiết bị của hãng đó.');

  // công cụ chẩn đoán (0.4)
  ToolX := TToolPages.CreatePages(Self, ToolNav);
  ToolX.OnWatchExpiry := @ToolWatchExpiry;
  // Đo tốc độ LAN (TNK_TOOL=11)
  pg := ToolNav.AddPage(_('Đo tốc độ LAN'), 'gauge');
  BwPanel := TBwPanel.CreatePanel(Self, pg, EnvUtf8('TNK_DEMO') <> '');
  BwPanel.OnStatus := @AuditStatus;
  // Tra cứu hiện trường – trang cuối (TNK_TOOL=12)
  pg := ToolNav.AddPage(_('Tra cứu'), 'book-open');
  RefPanel := TRefPanel.CreateRef(Self, pg);
  RefPanel.OnApp := @RefApp;
  // Kiểm tra email tên miền (TNK_TOOL=13) – nhóm Chẩn đoán, cạnh DNS / SSL/TLS
  pg := ToolNav.AddPage(_('Email tên miền'), 'mail-check');
  MailPanel := TMailPanel.CreatePanel(Self, pg, EnvUtf8('TNK_DEMO') <> '');
  MailPanel.OnStatus := @AuditStatus;
  // Lệch giờ & NTP (TNK_TOOL=14) – nhóm Mạng nội bộ
  pg := ToolNav.AddPage(_('Lệch giờ & NTP'), 'clock');
  NtpPanel := TNtpPanel.CreatePanel(Self, pg, EnvUtf8('TNK_DEMO') <> '');
  NtpPanel.OnStatus := @AuditStatus;
  NtpPanel.OnAlerts := @HandleAlerts;
  { xếp theo 3 nhóm (chỉ đổi thứ tự hiển thị – TNK_TOOL / PageAt giữ chỉ số cũ):
    0 Ping · 1 Quét cổng · 2 Subnet · 3 WoL · 4 Tra MAC · 5 Traceroute · 6 DNS · 7 SSL/TLS · 8 Kiểm tra web · 9 WHOIS · 10 Nhận diện ·
    11 Đo tốc độ LAN · 12 Tra cứu · 13 Email tên miền · 14 Lệch giờ & NTP }
  with ToolNav do
  begin
    SetOrder([PageAt(0), PageAt(5), PageAt(6), PageAt(13), PageAt(8), PageAt(7), PageAt(9),
      PageAt(1), PageAt(10), PageAt(3), PageAt(11), PageAt(14),
      PageAt(2), PageAt(4), PageAt(12)]);
    SetGroup(PageAt(0), _('Chẩn đoán'));
    SetGroup(PageAt(1), _('Mạng nội bộ'));
    SetGroup(PageAt(2), _('Tính & tra'));
  end;
end;

procedure TMainForm.BuildHistoryTab;
var
  bar, pl, pr: TPanel;
  sp: TSplitter;
begin
  TsHistory := Pages.AddTabSheet;
  TsHistory.Caption := _('Lịch sử');
  bar := MkBar(TsHistory);
  MkBtn(bar, _('Mở kết quả'), 'folder-open', bkLight, @HistOpenClick);
  MkBtn(bar, _('Báo cáo HTML'), 'file-text', bkLight, @HistReportClick);
  MkBtn(bar, _('Xóa'), 'trash-2', bkLight, @HistDeleteClick);
  MkBtn(bar, _('Thư mục lịch sử'), 'folder', bkLight, @HistFolderClick);
  LblHist := MkLabel(bar, '', bar.Tag + S(12), S(16));
  LblHist.Font.Color := ClrMuted;
  pl := TPanel.Create(Self);
  pl.Parent := TsHistory;
  pl.Align := alLeft;
  pl.Width := S(460);
  pl.BevelOuter := bvNone;
  pl.Color := ClrBg;
  sp := TSplitter.Create(Self);
  sp.Parent := TsHistory;
  sp.Align := alLeft;
  sp.Left := pl.Width + 1;
  pr := TPanel.Create(Self);
  pr.Parent := TsHistory;
  pr.Align := alClient;
  pr.BevelOuter := bvNone;
  pr.Color := ClrBg;
  LvHist := MkList(pl, [_('Thời gian'), _('Dải quét'), _('Thiết bị')], [140, 200, 80]);
  LvHist.OnSelectItem := @HistSelect;
  LvHist.OnDblClick := @HistOpenClick;
  LvDiff := MkList(pr, [_('Thay đổi so với lần trước'), _('Địa chỉ IP'), _('Tên máy'), _('Chi tiết')],
    [170, 120, 170, 300]);
end;

function MkBtnAt(P: TWinControl; const Cap, Ico: string; K: TBtnKind; Ev: TNotifyEvent; X, Y: Integer): TTnkButton;
begin
  Result := TTnkButton.Create(P.Owner);
  Result.Parent := P;
  Result.Kind := K;
  Result.Icon := Ico;
  Result.Caption := Cap;
  Result.Height := S(32);
  Result.FitWidth;
  Result.SetBounds(X, Y, Result.Width, S(32));
  Result.OnClick := Ev;
end;

procedure TMainForm.BuildSettingsTab;
var
  box: TScrollBox;
  bar: TPanel;
  b: TTnkButton;
  y, lx, fx, fw, i: Integer;
  ka: TKitAction;

  { dòng chữ mờ toàn chiều rộng (trang Ứng dụng liên kết – như Note của tFolderAudit) }
  function KitNote(const T: string; H: Integer): TLabel;
  begin
    Result := TLabel.Create(Self);
    Result.Parent := box;
    Result.AutoSize := False;
    Result.WordWrap := True;
    Result.ShowAccelChar := False;
    Result.Font.Color := ClrMuted;
    Result.Caption := T;
    Result.SetBounds(lx, y - S(4), S(760), S(H));
    Inc(y, S(H) + S(4));
  end;

  procedure Page(const ACap, AIcon: string);
  var
    pg: TPanel;
  begin
    if box <> nil then
      with TLabel.Create(Self) do
      begin
        Parent := box;
        Caption := ' ';
        SetBounds(lx, y + S(16), S(10), S(10));
      end;
    if ACap = '' then
      Exit;
    pg := SetNav.AddPage(ACap, AIcon);
    box := TScrollBox.Create(Self);
    box.Parent := pg;
    box.Align := alClient;
    box.BorderStyle := bsNone;
    box.Color := clWhite;
    box.HorzScrollBar.Visible := False;
    box.VertScrollBar.Tracking := True;
    y := S(6);
  end;

  procedure Sec(const T: string);
  var
    l: TLabel;
  begin
    Inc(y, S(10));
    l := TLabel.Create(Self);
    l.Parent := box;
    l.ShowAccelChar := False;
    l.Caption := T;
    l.Font.Name := UIFontHead;
    l.Font.Style := [fsBold];
    l.Font.Size := FS(10);
    l.Font.Color := ClrInk;
    l.SetBounds(lx, y, S(600), S(22));
    Inc(y, S(30));
  end;

  procedure Lb(const T: string);
  var
    l: TLabel;
  begin
    l := TLabel.Create(Self);
    l.Parent := box;
    l.Caption := T;
    l.ShowAccelChar := False;
    l.Font.Color := ClrText;
    l.AutoSize := False;
    l.WordWrap := True;
    l.SetBounds(lx, y + S(4), fx - lx - S(12), S(40));
  end;

  procedure Note(const T: string);
  var
    l: TLabel;
  begin
    l := TLabel.Create(Self);
    l.Parent := box;
    l.AutoSize := False;
    l.WordWrap := True;
    l.ShowAccelChar := False;
    l.Caption := T;
    l.Font.Size := FS(8);
    l.Font.Color := ClrMuted;
    l.SetBounds(fx, y - S(4), fw, S(18) * (1 + Length(T) div 90));
    Inc(y, l.Height + S(4));
  end;

  function Ed(const T: string; const N: string = ''): TEdit;
  begin
    Lb(T);
    Result := TEdit.Create(Self);
    Result.Parent := box;
    Result.SetBounds(fx, y, fw, S(28));
    Inc(y, S(36));
    if N <> '' then
      Note(N);
  end;

  function Co(const T: string; const Items: array of string; const N: string = ''): TTnkCombo;
  var
    it: string;
  begin
    Lb(T);
    Result := TTnkCombo.Create(Self);
    Result.Parent := box;
    Result.Style := csDropDownList;
    for it in Items do
      Result.Items.Add(it);
    Result.SetBounds(fx, y, S(240), S(28));
    Inc(y, S(36));
    if N <> '' then
      Note(N);
  end;

  function Sp(const T: string; AMin, AMax: Integer; const N: string = ''): TTnkSpin;
  begin
    Lb(T);
    Result := TTnkSpin.Create(Self);
    Result.Parent := box;
    Result.MinValue := AMin;
    Result.MaxValue := AMax;
    Result.SetBounds(fx, y, S(140), S(28));
    Inc(y, S(36));
    if N <> '' then
      Note(N);
  end;

  function Cb(const T: string; const N: string = ''): TCheckBox;
  begin
    Result := TCheckBox.Create(Self);
    Result.Parent := box;
    Result.Caption := T;
    Result.SetBounds(fx, y, fw, S(24));
    Inc(y, S(30));
    if N <> '' then
      Note(N);
  end;

begin
  TsSettings := Pages.AddTabSheet;
  TsSettings.Caption := _('Cài đặt');
  bar := MkBar(TsSettings);
  b := MkBtn(bar, _('Lưu cài đặt'), 'check', bkPrimary, @SaveSettingsClick);
  b.Upper := True;
  SetNav := TTnkSubNav.CreateNav(Self, TsSettings, True);
  box := nil;
  lx := S(24);
  fx := S(280);
  fw := S(600);
  y := S(6);

  Page(_('Chung'), 'settings-2');
  Sec(_('Giao diện'));
  CLang := Co(_('Ngôn ngữ'), [_('Theo hệ thống'), 'Tiếng Việt', 'English'],  {noi18n}
    _('Đổi nhanh bằng nút trên thanh đầu. Áp dụng ngay, không cần mở lại app.'));
  CZoom := Co(_('Cỡ chữ & giao diện'), []);
  for i := 0 to High(UI_ZOOMS) do
    CZoom.Items.Add(IntToStr(UI_ZOOMS[i]) + '%');
  XPromo := Cb(_('Hiện ô giới thiệu app tinsoftware ở thanh trạng thái'));

  Page(_('Quét'), 'radar');
  Sec(_('Tốc độ'));
  SThreads := Sp(_('Số luồng quét'), 1, 256, _('Nhiều luồng quét nhanh hơn; mạng yếu / Wi-Fi nên để 32–64.'));
  STimeout := Sp(_('Thời gian chờ (ms)'), 100, 5000,
    _('Chờ trả lời mỗi lần thăm dò. Mạng nội bộ 500–800 ms; qua VPN / chi nhánh xa 1500–3000 ms.'));
  STimeout.Increment := 100;
  Sec(_('Thông tin thu thập'));
  XResolve := Cb(_('Tra tên DNS ngược (PTR)'));
  XNetBios := Cb(_('Hỏi tên NetBIOS & thư mục chia sẻ SMB (máy Windows, NAS Samba)'));
  XBanners := Cb(_('Đọc dòng chào dịch vụ trên cổng mở (banner – phiên bản SSH, máy chủ web…)'));
  XTrace := Cb(_('Dò đường (traceroute) tới Internet & từng mạng ở xa – sơ đồ vẽ đúng router biên, cổng VPN, mạng con'));
  XSaveHist := Cb(_('Lưu lịch sử quét & so sánh với lần trước'));
  SHistDays := Sp(_('Giữ lịch sử quét (ngày)'), 0, 3650,
    _('Lần quét cũ hơn được xóa khi lưu lần mới (luôn giữ 20 lần gần nhất). 0 = giữ mãi.'));
  Sec(_('Nhận diện thiết bị'));
  XDeep := Cb(_('Hỏi tên mDNS (.local) cho thiết bị chưa có tên khi quét'));
  ESnmpComm := Ed(_('SNMP community (chỉ đọc)'),
    _('Dùng khi đọc switch & cổng, máy in & UPS, nhận diện thiết bị. tNetKit không thử đoán community.'));

  Page(_('Phạm vi & nhật ký'), 'shield-check');
  Sec(_('Phạm vi được phép quét'));
  Lb('');
  with TLabel.Create(Self) do
  begin
    Parent := box;
    AutoSize := False;
    WordWrap := True;
    ShowAccelChar := False;
    Caption := _(ScopeNote);
    Font.Color := ClrWarn;
    SetBounds(lx, y, fx + fw - lx, S(40));
  end;
  Inc(y, S(48));
  XAllowPublic := Cb(_('Cho quét địa chỉ IP công cộng (ngoài mạng nội bộ)'),
    _('Mặc định chỉ quét dải nội bộ 10.x, 172.16–31.x, 192.168.x, 100.64/10. Chỉ bật khi đã có văn bản cho phép.'));
  EExtraScope := Ed(_('Dải công cộng được phép thêm'),
    _('Khi chưa bật ô trên: các dải công cộng được phép (VD IP tĩnh của công ty 203.0.113.0/29), cách nhau dấu phẩy.'));
  Sec(_('Nhật ký kiểm toán'));
  Lb(_('Mọi lần quét, quét cổng, Wake-on-LAN đều được ghi (thời gian, tài khoản, dải).'));
  b := TTnkButton.Create(Self);
  b.Parent := box;
  b.Kind := bkLight;
  b.Icon := 'file-text';
  b.Caption := _('Mở nhật ký');
  b.Height := S(32);
  b.FitWidth;
  b.SetBounds(fx, y, b.Width, S(32));
  b.OnClick := @AuditClick;
  Inc(y, S(44));
  Lb(_('Thư mục dữ liệu'));
  b := TTnkButton.Create(Self);
  b.Parent := box;
  b.Kind := bkLight;
  b.Icon := 'folder-open';
  b.Caption := DataDir;
  b.Height := S(32);
  b.FitWidth;
  b.SetBounds(fx, y, Min(b.Width, fw), S(32));
  b.OnClick := @DataDirClick;
  Inc(y, S(44));

  Page(_('Cảnh báo & lịch quét'), 'bell');
  Sec(_('Gửi cảnh báo khi'));
  Note(_('Nhật ký cảnh báo trong app luôn miễn phí; gửi ra Telegram / email / webhook là tính năng PRO.'));
  XAlertOn := Cb(_('Bật cảnh báo'), _('Ghi vào nhật ký cảnh báo và gửi qua các kênh bên dưới (nếu đã điền).'));
  XAlertNew := Cb(_('Thiết bị lạ (lần đầu thấy, chưa duyệt)'));
  XAlertArp := Cb(_('MAC router thay đổi / nghi giả mạo ARP / một MAC nhiều IP'));
  XAlertPorts := Cb(_('Thiết bị đổi cổng mở'));
  XAlertGone := Cb(_('Thiết bị đã duyệt không còn thấy'));
  Sec(_('Hoạt động mạng của máy này'));
  Note(_('Máy này › Hoạt động mạng. Windows: chỉ đo được khi tNetKit chạy quyền quản trị (nút Chạy quyền quản trị); ghi và cảnh báo trong lúc app (hoặc khay) đang chạy.'));
  XNetRecord := Cb(_('Ghi mức dùng dữ liệu theo ứng dụng') + ProSuffix, _('Lưu theo ngày · ứng dụng · mạng (chỉ tên và số byte), giữ 13 tháng.'));
  SNetAlertMbps := Sp(_('Báo khi ứng dụng dùng quá (Mbps)') + ProSuffix, 0, 10000, _('0 = tắt.'));
  SNetAlertMin := Sp(_('liên tục (phút)'), 1, 240);
  XNetAlertNew := Cb(_('Báo ứng dụng lần đầu ra mạng') + ProSuffix, _('Lần chạy đầu chỉ ghi nhận các ứng dụng đang có, không báo.'));
  Sec('Telegram');  {noi18n}
  ETgToken := Ed(_('Mã bot (bot token)'), _('Tạo bot với @BotFather, nhắn cho bot một tin rồi lấy chat id (VD qua @userinfobot).'));
  ETgToken.PasswordChar := '*';
  ETgChat := Ed('Chat id');  {noi18n}
  b := TTnkButton.Create(Self);
  b.Parent := box;
  b.Kind := bkLight;
  b.Icon := 'bell';
  b.Caption := _('Gửi thử');
  b.Tag := 0;
  b.FitWidth;
  b.SetBounds(fx, y, b.Width, S(32));
  b.OnClick := @TestAlertClick;
  Inc(y, S(44));
  Sec(_('Email (SMTP)'));
  ESmtpHost := Ed(_('Máy chủ SMTP'), _('VD smtp.gmail.com (dùng mật khẩu ứng dụng) hoặc máy chủ thư nội bộ.'));
  SSmtpPort := Sp(_('Cổng'), 1, 65535);
  CSmtpSec := Co(_('Bảo mật'), [_('Không mã hóa'), 'STARTTLS', 'SSL/TLS']);  {noi18n}
  ESmtpUser := Ed(_('Tài khoản'));
  ESmtpPass := Ed(_('Mật khẩu'), _('Lưu mã hóa theo tài khoản Windows (DPAPI).'));
  ESmtpPass.PasswordChar := '*';
  ESmtpFrom := Ed(_('Người gửi'));
  ESmtpTo := Ed(_('Người nhận'), _('Nhiều địa chỉ cách nhau dấu phẩy.'));
  b := TTnkButton.Create(Self);
  b.Parent := box;
  b.Kind := bkLight;
  b.Icon := 'bell';
  b.Caption := _('Gửi thử');
  b.Tag := 1;
  b.FitWidth;
  b.SetBounds(fx, y, b.Width, S(32));
  b.OnClick := @TestAlertClick;
  Inc(y, S(44));
  Sec('Webhook');  {noi18n}
  EWebhook := Ed('URL', _('POST JSON {text, content, alerts} – dùng được với Slack, Discord, Microsoft Teams, Zalo OA qua máy chủ trung gian, n8n…'));  {noi18n}
  b := TTnkButton.Create(Self);
  b.Parent := box;
  b.Kind := bkLight;
  b.Icon := 'bell';
  b.Caption := _('Gửi thử');
  b.Tag := 2;
  b.FitWidth;
  b.SetBounds(fx, y, b.Width, S(32));
  b.OnClick := @TestAlertClick;
  Inc(y, S(44));
  Sec(_('Quét định kỳ'));
  XSchedOn := Cb(_('Tự quét định kỳ khi app đang mở') + ProSuffix,
    _('Máy chủ / máy luôn bật: dùng dòng lệnh tNetKit-cli --agent (chạy nền, không cần mở cửa sổ) – xem Hướng dẫn dòng lệnh.'));
  ESchedTarget := Ed(_('Dải quét'), _('Trống = dải đang chọn trên thanh quét.'));
  SSchedEvery := Sp(_('Mỗi (phút)'), 5, 1440);
  XTrayClose := Cb(_('Bấm đóng cửa sổ = thu nhỏ xuống khay (lịch quét & giám sát chạy tiếp)'));

  Page(_('Trợ lý AI (MCP)'), 'bot');
  Sec(_('Trợ lý AI qua MCP'));
  KitNote(_('tNetKit có máy chủ MCP (Model Context Protocol): Claude Desktop, VS Code, Cursor… đọc kho thiết bị, lịch sử, cảnh báo và chạy công cụ ngay trong cuộc trò chuyện.') +
    ' ' + _('Trợ lý AI tự chạy tNetKit-cli --mcp – không cần mở app.') + ' ' +
    _('Dữ liệu chỉ đi tới trợ lý AI bạn dùng, không qua tinsoftware.'), 58);
  XMcpScan := Cb(_('Cho trợ lý AI quét mạng (vẫn chỉ trong phạm vi được phép, ghi nhật ký)'),
    _('Tắt = trợ lý chỉ đọc kết quả có sẵn và dùng công cụ chẩn đoán.'));
  { thêm nhanh: tự ghi đúng tệp cấu hình của từng trợ lý AI (tnk_mcpclients – skill tkit-link mục 7a, giống tFolderAudit) }
  Sec(_('Thêm nhanh vào trợ lý AI trên máy này'));
  KitNote(_('tNetKit tự ghi đúng tệp cấu hình (cả Claude Desktop bản Microsoft Store): sao lưu tệp cũ, giữ nguyên mục khác,') + ' ' +
    _('tự sửa tệp lỗi do dán thêm khối { } hoặc dán nhầm vào "preferences". Xong thì thoát hẳn trợ lý AI rồi mở lại.'), 62);
  b := MkBtnAt(box, _('Thêm vào mọi trợ lý AI có trên máy'), 'plug', bkPrimary, @McpCliClick, lx, y);
  b.Tag := 9999;
  Inc(y, S(46));
  SetLength(LblMcpCli, Length(MCP_CLIENTS));
  for i := 0 to High(MCP_CLIENTS) do
  begin
    LblMcpCli[i] := TLabel.Create(Self);
    LblMcpCli[i].Parent := box;
    LblMcpCli[i].ShowAccelChar := False;
    LblMcpCli[i].AutoSize := False;
    LblMcpCli[i].Layout := tlCenter;
    LblMcpCli[i].SetBounds(lx, y, S(480), S(30));
    b := MkBtnAt(box, _('Thêm / sửa'), 'plus', bkLight, @McpCliClick, lx + S(490), y);
    b.Height := S(30);
    b.Tag := i * 10;
    b := MkBtnAt(box, _('Gỡ'), 'trash-2', bkLight, @McpCliClick, b.Left + b.Width + S(8), y);
    b.Height := S(30);
    b.Tag := i * 10 + 1;
    Inc(y, S(36));
  end;
  McpCliRefresh;
  Inc(y, S(6));
  Sec(_('Hoặc tự sửa tay'));
  KitNote(_('Claude Desktop › Settings › Developer › Edit Config. Tệp đã có nội dung: chỉ chép phần "mcpServers": {…} vào bên trong cặp { } ngoài cùng – không dán thêm khối { } thứ hai.'), 40);
  Lb(_('Cấu hình mẫu (claude_desktop_config.json)'));
  MMcpCfg := TMemo.Create(Self);
  MMcpCfg.Parent := box;
  MMcpCfg.ReadOnly := True;
  MMcpCfg.ScrollBars := ssAutoBoth;
  MMcpCfg.Text := McpConfigSnippet;
  MMcpCfg.SetBounds(fx, y, fw, S(150));
  Inc(y, S(158));
  b := TTnkButton.Create(Self);
  b.Parent := box;
  b.Kind := bkLight;
  b.Icon := 'clipboard-copy';
  b.Caption := _('Sao chép cấu hình');
  b.FitWidth;
  b.SetBounds(fx, y, b.Width, S(32));
  b.OnClick := @CopyMcpClick;
  Inc(y, S(44));
  KitNote(_('Claude Code (cấu hình riêng) – chạy trong cửa sổ lệnh, rồi kiểm tra bằng claude mcp list:') + LineEnding +
    'claude mcp add --scope user tnetkit -- "' + McpCliExe + '" --mcp', 44);  {noi18n}
  Sec(_('Kết nối xong – dùng thế nào?'));
  KitNote(_('Hỏi bằng lời trong khung chat, trợ lý AI tự gọi tnetkit. Lần đầu trợ lý hỏi quyền chạy công cụ: chọn Allow / Always allow. Ví dụ:') +
    LineEnding + '• ' + _('Mạng của tôi có thiết bị lạ nào không? Liệt kê theo IP, MAC, nhà sản xuất.') +
    LineEnding + '• ' + _('So sánh hai lần quét gần nhất – máy nào mới, máy nào mất?') +
    LineEnding + '• ' + _('Máy nào đang mở Telnet, FTP hay RDP? Nên xử lý thế nào?') +
    LineEnding + '• ' + _('Chẩn đoán vì sao máy này không vào được Internet.'), 110);
  Sec(_('Bảng điều khiển web (chỉ xem)'));
  SServePort := Sp(_('Cổng web'), 1024, 65535,
    _('Chạy trên máy chủ: tNetKit-cli --agent --serve --bind 0.0.0.0 – xem kho thiết bị, cảnh báo, giám sát từ trình duyệt trong mạng nội bộ.'));
  Lb(_('Mã truy cập'));
  LblToken := TLabel.Create(Self);
  LblToken.Parent := box;
  LblToken.ShowAccelChar := False;
  LblToken.Font.Name := UIFontHead;
  LblToken.SetBounds(fx, y + S(6), S(280), S(22));
  b := TTnkButton.Create(Self);
  b.Parent := box;
  b.Kind := bkLight;
  b.Icon := 'refresh-cw';
  b.Caption := _('Tạo mã mới');
  b.FitWidth;
  b.SetBounds(fx + S(290), y, b.Width, S(32));
  b.OnClick := @NewTokenClick;
  Inc(y, S(44));
  { tKit Link – bố cục & chữ giống hệt tFolderAudit / tVideoAuto: skill tkit-link mục 6a (mọi chữ & biểu tượng lấy từ tkit_link) }
  Page(KitLinkTitle, KIT_LINK_ICON);
  Sec(KitLinkTitle);
  KitNote(KitLinkIntro, 62);
  for i := 0 to High(KIT_APPS) do
  begin
    if KIT_APPS[i].Key = 'tnk' then   {noi18n}
      Continue;
    Sec(KIT_APPS[i].Name);
    KitNote(KitAppDesc(KIT_APPS[i].Key), 40);
    FKitLbl[i] := KitNote('', 22);
    b := nil;
    for ka := Low(TKitAction) to High(TKitAction) do
    begin
      if b = nil then
        b := MkBtnAt(box, KitActionCaption(ka), KIT_ACTION_ICON[ka], bkPrimary, @KitActClick, lx, y)
      else
        b := MkBtnAt(box, KitActionCaption(ka), KIT_ACTION_ICON[ka], bkLight, @KitActClick, b.Left + b.Width + S(10), y);
      b.Tag := i * 10 + Ord(ka);
      if ka = kaMove then
        FKitMove[i] := b
      else if ka = kaAbout then
        FKitAbout[i] := b;
    end;
    Inc(y, S(44));
  end;
  RefreshKitApps;
  { extension trình duyệt tKit tinsoftware (Native Messaging – tkit_browser, giống hệt mọi app tKit) }
  Sec(_('Trình duyệt – extension tKit tinsoftware'));
  KitNote(_('Kết nối để extension tKit tinsoftware (Chrome, Edge, Brave, Cốc Cốc, Firefox) gọi được tNetKit trên máy này.') + ' ' +
    _('Chuột phải lên IP / MAC / tên miền › ping, quét cổng, tra MAC, WHOIS, tra Kho thiết bị. Không mở cổng mạng; extension không đọc lịch sử duyệt web.'), 40);
  FBrowserLbl := KitNote('', 22);
  b := MkBtnAt(box, _('Kết nối trình duyệt'), 'link', bkPrimary, @BrowserConnectClick, lx, y);
  b.Upper := True;
  MkBtnAt(box, _('Gỡ kết nối'), 'unlink', bkLight, @BrowserRemoveClick, b.Left + b.Width + S(10), y);
  Inc(y, S(48));
  RefreshBrowser;
  { Bản quyền & cập nhật – bố cục giống tFolderAudit (trang cuối của Cài đặt) }
  Page(_('Bản quyền & cập nhật'), 'badge-check');
  Sec(_('Bản quyền Pro'));
  LblPro := KitNote(ProSettingsText, 40);
  LblPro.Font.Color := ProStateColor;
  Inc(y, S(6));
  b := MkBtnAt(box, _('Kích hoạt Pro…'), 'key', bkPrimary, @SProActivate, lx, y);
  MkBtnAt(box, _('Mua bản quyền'), 'shopping-cart', bkLight, @SBuyClick, b.Left + b.Width + S(10), y);
  Inc(y, S(48));
  KitNote(_('Máy không có Internet: Kích hoạt Pro hiện "Mã máy này" – lấy mã cho máy đó ở tbox.tinsoftware.net/activate bằng điện thoại hoặc máy khác.'), 40);
  KitNote(_('Quét, kho thiết bị, sơ đồ, công cụ chẩn đoán luôn miễn phí. Pro: gửi cảnh báo, quét định kỳ, giám sát nhiều mục, nhiều máy trạm / chi nhánh, bảng điều khiển web trong mạng.'), 40);
  Sec(_('Cập nhật'));
  XAutoUpd := Cb(_('Tự kiểm tra bản mới khi mở app'));
  XAutoUpd.Left := lx;
  XAutoUpd.ShowHint := True;
  XAutoUpd.Hint := _('Hỏi GitHub có bản mới khi mở app (cách nhau ≥ 6 giờ) – không gửi dữ liệu');
  XAutoInst := Cb(_('Tự cập nhật: tự tải bản mới và khởi động lại'));
  XAutoInst.Left := lx;
  XAutoInst.ShowHint := True;
  XAutoInst.Hint := _('Tải ở nền; khi không quét sẽ đếm ngược 10 giây rồi tNetKit tự mở lại bản mới (bấm Để sau thì cài khi thoát app).');
  Inc(y, S(4));
  b := MkBtnAt(box, _('Kiểm tra bản mới'), 'refresh-cw', bkLight, @SCheckUpdate, lx, y);
  LblUpd := KitNote('', 34);
  LblUpd.SetBounds(b.Left + b.Width + S(12), b.Top + S(2), S(520), S(34));
  LblUpd.Font.Size := FS(8);
  Inc(y, S(44) - S(38));
  b := MkBtnAt(box, _('Dọn dẹp bản cũ'), 'trash-2', bkLight, @SCleanUpdates, lx, y);
  LblClean := KitNote('', 34);
  LblClean.SetBounds(b.Left + b.Width + S(12), b.Top + S(2), S(520), S(34));
  LblClean.Font.Size := FS(8);
  Inc(y, S(44) - S(38));
  ShowLeftovers;
  EProxy := Ed(_('Proxy (khi kiểm tra bản mới)'), _('VD http://proxy.congty.vn:3128 – để trống nếu không dùng.'));
  Sec(_('Thư mục cài'));
  LblInstDir := KitNote('', 40);
  b := MkBtnAt(box, _('Mở thư mục'), 'folder-open', bkLight, @SInstOpenClick, lx, y);
  MkBtnAt(box, _('Di chuyển…'), 'folder-input', bkLight, @SMoveSelfClick, b.Left + b.Width + S(10), y);
  Inc(y, S(44));
  KitNote(_('Di chuyển… chép cả thư mục cài sang chỗ mới (giữ cấu hình, dữ liệu portable), mở lại app ở chỗ mới rồi xóa chỗ cũ; tự sửa lối tắt, hẹn giờ ngủ / dậy, trợ lý AI, khởi động cùng máy.'), 50);
  RefreshKitApps;
  KitNote(AppName + ' ' + AppVersion + ' · ' + _('Bản mới lấy từ trang phát hành chính thức (GitHub Releases), kiểm tra mã SHA-256 trước khi cài.'), 40);
  Page('', '');
end;

{ ---------- bố cục ---------- }

procedure TMainForm.LayoutHeader;
begin
  // nút phiên bản đầy đủ chữ; thiếu chỗ (dãy nút đè lên logo) → thu còn biểu tượng + số phiên bản
  FVerCompact := False;
  LayoutHeaderOnce;
  if (Header.LogoWidth > 0) and (Header.Width - HdrBar.Width < Header.LogoWidth + S(12)) then
  begin
    FVerCompact := True;
    LayoutHeaderOnce;
  end;
end;

procedure TMainForm.LayoutHeaderOnce;
var
  x: Integer;

  procedure Put(B: TTnkButton);
  begin
    if not B.Visible then
      Exit;
    B.Height := S(34);
    B.FitWidth;
    B.SetBounds(x, S(13), B.Width, S(34));
    Inc(x, B.Width + IfThen((B = BtnVer) or (B = BtnAdmin), S(10), S(4)));
  end;

begin
  x := S(10);
  // nút phiên bản ĐẦU dãy (tGKIT mục 5) – vị trí cố định ở mọi app tKit, rồi nút trạng thái Quyền quản trị
  BtnVer.Caption := IfThen(FVerCompact, FVerShort, FVerFull);
  Put(BtnVer);
  Put(BtnAdmin);
  Put(BtnLang);
  Put(BtnZoom);
  Put(BtnHelp);
  Put(BtnAbout);
  Put(BtnSettings);   // Cài đặt ở góc phải ngoài cùng
  HdrBar.Width := x + S(2);
end;

procedure TMainForm.ScanBarResize(Sender: TObject);
var
  x, w, h, pass: Integer;
  lbls: Boolean;

  { đặt nhãn mờ ngay bên trái điều khiển C; ẩn khi thanh hẹp – trả về mép trái mới }
  function PlaceLbl(L: TLabel; R: Integer): Integer;
  var
    tw: Integer;
  begin
    L.Visible := lbls;
    if not lbls then
      Exit(R);
    tw := L.Canvas.TextWidth(L.Caption) + S(4);
    L.SetBounds(R - S(8) - tw, (h - L.Canvas.TextHeight('Ag')) div 2, tw, L.Canvas.TextHeight('Ag') + S(2));
    Result := L.Left;
  end;

begin
  h := ScanBar.ClientHeight;
  x := S(16);
  LblTarget.SetBounds(x, (h - LblTarget.Canvas.TextHeight('Ag')) div 2, LblTarget.Canvas.TextWidth(LblTarget.Caption) + S(4),
    LblTarget.Canvas.TextHeight('Ag') + S(2));
  Inc(x, LblTarget.Width + S(8));
  BtnIfaces.SetBounds(ScanBar.ClientWidth - S(14) - S(36), (h - S(36)) div 2, S(36), S(36));
  BtnExport.FitWidth;
  BtnExport.SetBounds(BtnIfaces.Left - S(8) - BtnExport.Width, (h - S(36)) div 2, BtnExport.Width, S(36));
  BtnScan.FitWidth;
  BtnScan.SetBounds(BtnExport.Left - S(10) - Max(S(120), BtnScan.Width), (h - S(36)) div 2, Max(S(120), BtnScan.Width), S(36));
  // lần 1 có nhãn "Chế độ" / "Cổng"; ô dải quét quá hẹp thì lần 2 bỏ nhãn (ô chọn vẫn có gợi ý)
  for pass := 0 to 1 do
  begin
    lbls := pass = 0;
    w := CPorts.IdealWidth(S(240));
    CPorts.SetBounds(BtnScan.Left - S(14) - w, (h - S(30)) div 2, w, S(30));
    w := CMode.IdealWidth(S(200));
    CMode.SetBounds(PlaceLbl(LblPorts, CPorts.Left) - S(16) - w, (h - S(30)) div 2, w, S(30));
    BtnNet24.FitWidth;
    BtnNet24.SetBounds(PlaceLbl(LblMode, CMode.Left) - S(16) - BtnNet24.Width, (h - S(36)) div 2, BtnNet24.Width, S(36));
    BtnLocalNets.SetBounds(BtnNet24.Left - S(6) - S(36), (h - S(36)) div 2, S(36), S(36));
    if BtnLocalNets.Left - S(8) - x >= S(300) then
      Break;
  end;
  CTarget.SetBounds(x, (h - S(30)) div 2, Max(S(160), BtnLocalNets.Left - S(8) - x), S(30));
end;

procedure TMainForm.StatusResize(Sender: TObject);
var
  r, h, th: Integer;
begin
  r := StatusBar.ClientWidth;
  h := StatusBar.ClientHeight;
  if Promo.Visible then
  begin
    Promo.Width := Promo.PreferredWidth(Max(S(200), StatusBar.ClientWidth div 3));
    Promo.SetBounds(r - Promo.Width, 0, Promo.Width, h);
    r := Promo.Left - S(10);
  end
  else
    Dec(r, S(12));
  if Prog.Visible then
  begin
    Prog.SetBounds(r - S(260), 0, S(260), h);
    r := Prog.Left - S(10);
  end;
  th := LblStatus.Canvas.TextHeight('Ag');
  LblStatus.SetBounds(S(12), (h - th) div 2, Max(S(100), r - S(12)), th + S(2));
end;

procedure TMainForm.SetStatus(const Msg: string);
begin
  if SvcRebuilding or (LblStatus = nil) then
    Exit;   // đang huỷ giao diện cũ (panel báo trạng thái khi dừng) – thanh trạng thái có thể đã huỷ
  LblStatus.Caption := Msg;
end;

procedure TMainForm.FillTargets;
var
  ifs: TNetIfaceArray;
  loc: TStringArray;
  i: Integer;
  t: string;
begin
  CTarget.Items.BeginUpdate;
  try
    CTarget.Items.Clear;
    loc := LocalSubnets(0);
    if Length(loc) > 1 then
      CTarget.Items.Add(String.Join(', ', loc));
    ifs := nil;
    if EnvUtf8('TNK_DEMO') <> '1' then
      ifs := ListIfaces;
    for i := 0 to High(loc) do
      if CTarget.Items.IndexOf(loc[i]) < 0 then
        CTarget.Items.Add(loc[i]);
    for i := 0 to High(ifs) do
    begin
      if IfaceIsVirtual(ifs[i]) then
        Continue;
      t := IfaceSubnet(ifs[i]);
      if CTarget.Items.IndexOf(t) < 0 then
        CTarget.Items.Add(t);
    end;
    for i := 0 to Store.Settings.RecentTargets.Count - 1 do
      if CTarget.Items.IndexOf(Store.Settings.RecentTargets[i]) < 0 then
        CTarget.Items.Add(Store.Settings.RecentTargets[i]);
  finally
    CTarget.Items.EndUpdate;
  end;
  if Store.Settings.LastTarget <> '' then
    CTarget.Text := Store.Settings.LastTarget
  else if CTarget.Items.Count > 0 then
    CTarget.ItemIndex := 0;
end;

function TMainForm.PortSpecOfCombo: string;
begin
  case CPorts.ItemIndex of
    0: Result := '';
    1: Result := 'quick';
    2: Result := 'common';
    3: Result := 'all';
  else
    Result := Store.Settings.PortSpec;
  end;
end;

{ ---------- quét ---------- }

procedure TMainForm.ScanClick(Sender: TObject);
begin
  if FScanner <> nil then
    StopScan
  else
    StartScan;
end;

function TMainForm.ScanOptsFromSettings: TScanOptions;
var
  opt: TScanOptions;
begin
  opt := DefaultScanOptions;
  opt.PortSpec := PortSpecOfCombo;
  opt.Threads := Store.Settings.Threads;
  opt.TimeoutMs := Store.Settings.TimeoutMs;
  opt.Resolve := Store.Settings.Resolve;
  opt.NetBios := Store.Settings.NetBios;
  opt.Shares := Store.Settings.NetBios;
  opt.Mdns := Store.Settings.DeepIdentify;
  opt.Routes := Store.Settings.TraceRoutes;
  opt.Banners := Store.Settings.Banners;
  Result := opt;
end;

procedure TMainForm.StartScan;
var
  opt: TScanOptions;
  n: Integer;
  err, blocked, exp: string;
begin
  if FScanner <> nil then
    Exit;
  if FRescan <> nil then
    Exit;
  opt := ScanOptsFromSettings;
  opt.Targets := Trim(CTarget.Text);
  if not TScanner.Validate(opt, n, err) then
  begin
    if err = 'too-many' then
      MessageDlg(AppName, Format(_('Dải quá lớn – tối đa %d địa chỉ mỗi lần quét.'), [MAX_SCAN_HOSTS]), mtWarning, [mbOK], 0)
    else
      MessageDlg(AppName, _('Không hiểu dải / cổng: ') + err + LineEnding + LineEnding +
        _('Ví dụ: 192.168.1.0/24 · 192.168.1.10-50 · 10.0.0.5, 10.0.0.9'), mtWarning, [mbOK], 0);
    Exit;
  end;
  exp := ExpandLocalTargets(opt.Targets);
  if not CheckScope(opt.Targets, Store.Settings, blocked) then
  begin
    MessageDlg(AppName, Format(_('%s là địa chỉ công cộng (ngoài mạng nội bộ).'), [blocked]) + LineEnding + LineEnding +
      _(ScopeNote) + LineEnding + LineEnding +
      _('Nếu đã được phép: Cài đặt › Phạm vi & nhật ký.'), mtWarning, [mbOK], 0);
    Exit;
  end;
  if (opt.PortSpec = 'all') and (n > 16) and
    (MessageDlg(AppName, Format(_('Quét toàn bộ 65.535 cổng trên %d địa chỉ sẽ rất lâu. Tiếp tục?'), [n]),
      mtConfirmation, [mbYes, mbNo], 0) <> mrYes) then
    Exit;
  Store.Lock;
  Store.Settings.Remember(opt.Targets);
  Store.Unlock;
  Store.Save;
  AuditLog('scan', exp + ' ports=' + IfThen(opt.PortSpec = '', 'none', opt.PortSpec));
  FreeDevices(FDevs);
  FDiff := nil;
  FNewKeys.Clear;
  LvScan.Items.Clear;
  FRowAct.Clear;
  FExpanded.Clear;
  LblDiff.Caption := '';
  FScanTarget := exp;
  FScanWhen := Now;
  FLastVer := -1;
  // quét cập nhật: thiết bị đã biết trong dải hiện mờ "Chưa rõ" cho tới khi trả lời
  FLive := True;
  FOffSure := False;
  RebuildOffline;
  RefreshScanList;
  FScanner := TScanner.Create(opt);
  BtnScan.Caption := _('Dừng');
  BtnScan.Icon := 'square';
  BtnScan.Kind := bkWarn;
  ScanBarResize(nil);
  Prog.Visible := True;
  Prog.SetData(0, Format(_('0 / %d'), [n]), 101);
  StatusResize(nil);
  SetStatus(Format(_('Đang quét %d địa chỉ (%s)…'), [n, exp]));
  Pages.ActivePage := TsScan;
end;

procedure TMainForm.StopScan;
begin
  if FScanner <> nil then
  begin
    FScanner.Cancel;
    SetStatus(_('Đang dừng…'));
  end;
end;

procedure TMainForm.ScanFinished;
var
  sc: TScanner;
  hist: THistArray;
  old: TDeviceArray;
  t: string;
  w: TDateTime;
  i, newCnt, n: Integer;
  cancelled: Boolean;
  before: TStringList;
  al: TAlertArray;
  scanErr: string;
begin
  al := nil;
  sc := FScanner;
  FScanner := nil;
  // quét lỗi giữa chừng: xử lý như dừng – không lưu lịch sử / kho, không cảnh báo "biến mất" sai
  scanErr := sc.Error;
  cancelled := sc.Cancelled or (scanErr <> '');
  FreeDevices(FDevs);
  FDevs := sc.Snapshot;
  FRoutes := sc.Routes;
  sc.Free;
  BtnScan.Caption := _('Quét');
  BtnScan.Icon := 'radar';
  BtnScan.Kind := bkPrimary;
  ScanBarResize(nil);
  Prog.Visible := False;
  StatusResize(nil);
  // thiết bị lần đầu thấy (chưa có trong kho) – tô "MỚI"
  FNewKeys.Clear;
  for i := 0 to High(FDevs) do
    if Store.FindKnown(DevKey(FDevs[i])) = nil then
      FNewKeys.Add(DevKey(FDevs[i]));
  // so với lần quét trước cùng dải
  FDiff := nil;
  if not cancelled then
  begin
    hist := ListHistory;
    for i := 0 to High(hist) do
      if hist[i].Target = FScanTarget then
      begin
        old := LoadScan(hist[i].FileName, t, w);
        FDiff := DiffScans(old, FDevs);
        FreeDevices(old);
        Break;
      end;
    before := KnownKeysSnapshot;
    try
      newCnt := Store.MergeScan(FDevs, FScanWhen);
      Store.SaveInventory;
      if Store.Settings.SaveHistory then
        SaveScan(FScanTarget, FScanWhen, FDevs, FRoutes);
      al := BuildScanAlerts(FDevs, FDiff, before, Store.Settings);
      Store.Save;
    finally
      before.Free;
    end;
  end
  else
    newCnt := 0;
  FOffSure := not cancelled;
  RebuildOffline;
  RefreshScanList;
  RefreshDevices;
  RefreshHistory;
  n := 0;
  for i := 0 to High(FDiff) do
    if FDiff[i].Kind <> dfGone then
      Inc(n);
  if Length(FDiff) > 0 then
    LblDiff.Caption := Format(_('%d thay đổi so với lần quét trước (xem thẻ Lịch sử)'), [Length(FDiff)])
  else
    LblDiff.Caption := '';
  if scanErr <> '' then
    SetStatus(Format(_('Quét bị lỗi, không lưu kết quả: %s'), [scanErr]))
  else if cancelled then
    SetStatus(Format(_('Đã dừng · %d thiết bị đang bật.'), [Length(FDevs)]))
  else if Length(FOffline) > 0 then
    SetStatus(Format(_('Xong · %d thiết bị đang bật · %d offline · %d lần đầu thấy · %s'), [Length(FDevs), Length(FOffline),
      newCnt, FormatDateTime('hh:nn:ss', Now)]))
  else
    SetStatus(Format(_('Xong · %d thiết bị đang bật · %d lần đầu thấy · %s'), [Length(FDevs), newCnt,
      FormatDateTime('hh:nn:ss', Now)]));
  if not cancelled then
  begin
    MapPanel.ScanDone(FDevs, FRoutes);
    IpamPanel.Recalc;
    // tổng quan mạng sau khi quét (chỉ trong mạng nội bộ; Internet khi bấm)
    if not FNetSumHidden and not DevInfo.Visible then
    begin
      NetSum.Visible := True;
      SpNetSum.Visible := True;
      SpNetSum.Left := NetSum.Left - SpNetSum.Width;
    end;
    NetSum.Refresh;
  end;
  if Length(al) > 0 then
    HandleAlerts(al, FScanTarget);
end;

{ thiết bị Offline (chế độ quét cập nhật, lần quét trong phiên): lấy từ kho thiết bị theo dải đang quét }
procedure TMainForm.RebuildOffline;
begin
  FreeDevices(FOffline);
  if FLive and (Store.Settings.ScanMode <> SCAN_FRESH) and (FScanTarget <> '') then
    FOffline := Store.OfflineKnown(FScanTarget, FDevs);
end;

procedure TMainForm.ModeChange(Sender: TObject);
begin
  Store.Lock;
  Store.Settings.ScanMode := IfThen(CMode.ItemIndex = 1, SCAN_FRESH, SCAN_UPDATE);
  Store.Unlock;
  Store.Save;
  if FScanner = nil then
  begin
    RebuildOffline;
    RefreshScanList;
  end;
end;

function TMainForm.FilterMatch(const F: string; const Cells: array of string): Boolean;
var
  c: string;
begin
  if F = '' then
    Exit(True);
  for c in Cells do
    if Pos(F, LowerCase(c)) > 0 then
      Exit(True);
  Result := False;
end;

{ sắp xếp bảng kết quả theo cột (bấm tiêu đề cột) }
var
  GSortCol: Integer = COL_IP;
  GSortDesc: Boolean = False;
  GScanWhen: TDateTime = 0;

{ lần cuối thấy: thiết bị trả lời lần này = lúc quét; Offline = theo kho thiết bị }
function SeenOf(D: TDevice): TDateTime;
var
  k: TKnown;
begin
  if D.Alive then
    Exit(GScanWhen);
  Result := 0;
  k := Store.FindKnown(DevKey(D));
  if k <> nil then
    Result := k.LastSeen;
end;

function ScanCmp(P1, P2: Pointer): Integer;
var
  a, b: TDevice;

  function KnownOf(D: TDevice; Note: Boolean): string;
  var
    k: TKnown;
  begin
    Result := '';
    k := Store.FindKnown(DevKey(D));
    if k <> nil then
      if Note then
        Result := k.Note
      else
        Result := k.Name;
  end;

  function Txt(const X, Y: string): Integer;
  begin
    // ô trống luôn xuống cuối
    if (X = '') <> (Y = '') then
      Exit(IfThen(X = '', 1, -1) * IfThen(GSortDesc, -1, 1));
    Result := AnsiCompareText(X, Y);
  end;

begin
  a := TDevice(P1);
  b := TDevice(P2);
  case GSortCol of
    0: Result := Ord(a.Kind) - Ord(b.Kind);
    COL_NAME: Result := Txt(KnownOf(a, False), KnownOf(b, False));
    COL_HOST: Result := Txt(a.DisplayName, b.DisplayName);
    COL_GROUP: Result := Txt(a.NbGroup, b.NbGroup);
    COL_MAC: Result := Txt(a.Mac, b.Mac);
    COL_VENDOR: Result := Txt(a.Vendor, b.Vendor);
    COL_KIND: Result := Txt(KindName(a.Kind), KindName(b.Kind));
    COL_PORTS: Result := Length(a.Ports) - Length(b.Ports);
    COL_USER: Result := Txt(a.NbUser, b.NbUser);
    COL_NOTE: Result := Txt(KnownOf(a, True), KnownOf(b, True));
    COL_RTT: Result := a.RttMs - b.RttMs;
    COL_SEEN: Result := CompareValue(SeenOf(a), SeenOf(b));
    COL_SWPORT: Result := Txt(SwPortOf(a.Mac), SwPortOf(b.Mac));
  else
    Result := 0;
  end;
  if GSortDesc then
    Result := -Result;
  if Result = 0 then
    Result := CompareValue(Int64(a.Ip), Int64(b.Ip)) * IfThen((GSortCol = COL_IP) and GSortDesc, -1, 1);
end;

function TMainForm.NetNameOf(D: TDevice): string;
var
  nets: TTargetNets;
  k: Integer;
begin
  Result := '';
  if D = nil then
    Exit;
  nets := TargetNets(FScanTarget);
  if Length(nets) < 2 then
    Exit;
  k := NetIndexOf(nets, D.Ip);
  if k >= 0 then
    Result := nets[k].Name;
end;

{ bảng kết quả: sắp xếp theo cột; quét nhiều dải → nhóm theo mạng (dòng tiêu đề Data = nil); thiết bị mở rộng →
  dòng con dịch vụ / thư mục chia sẻ (Data = thiết bị, ImageIndex = -1, thao tác ở FRowAct) }
procedure TMainForm.RefreshScanList;
var
  i, g, topIdx, n: Integer;
  d: TDevice;
  f, selIp: string;
  shown: Integer;
  nets: TTargetNets;
  multi: Boolean;
  rows: TList;
  all: TDeviceArray;     // thiết bị trả lời (FDevs) + Offline chưa thấy lại lần này
  live: TStringList;
  nOff: Integer;

  function NetName(D: TDevice): string;
  var
    k: Integer;
  begin
    k := NetIndexOf(nets, D.Ip);
    if k >= 0 then
      Result := nets[k].Name
    else
      Result := _('Khác');
  end;

  { "85 đang bật · 46 offline" (Offline chỉ khi có) }
  function CountText(Online, Offline: Integer; Short: Boolean = False): string;
  begin
    if Short and (Offline > 0) then
      Result := Format(_('%d đang bật'), [Online])
    else
      Result := Format(_('%d thiết bị đang bật'), [Online]);
    if Offline > 0 then
      if FOffSure then
        Result := Result + Format(_(' · %d offline'), [Offline])
      else
        Result := Result + Format(_(' · %d chưa rõ'), [Offline]);
  end;

  { máy không trả lời: Offline khi đã quét hết dải; đang quét / đã dừng giữa chừng: Chưa rõ }
  function OffText: string;
  begin
    if FOffSure then
      Result := 'Offline'  {noi18n}
    else
      Result := _('Chưa rõ');
  end;

  function SeenText(D: TDevice): string;
  var
    t: TDateTime;
  begin
    t := SeenOf(D);
    if t <= 0 then
      Exit('');
    if Trunc(t) = Date then
      Result := FormatDateTime('hh:nn', t)
    else
      Result := FormatDateTime('dd"/"mm"/"yyyy hh:nn', t);
  end;

  function Match(D: TDevice): Boolean;
  var
    k: TKnown;
    nm, nt: string;
  begin
    k := Store.FindKnown(DevKey(D));
    nm := '';
    nt := '';
    if k <> nil then
    begin
      nm := k.Name;
      nt := k.Note;
    end;
    Result := FilterMatch(f, [D.IpText, nm, nt, D.DisplayName, D.HostName, D.Mac, D.Vendor, KindName(D.Kind),
      D.PortsText(9999), D.NbGroup, D.NbUser, String.Join(' ', D.Shares), IfThen(multi, NetName(D), '')]);
  end;

  procedure AddRow(const Cells: array of string; Img: Integer; Data: Pointer; const Act: string);
  var
    li: TListItem;
    c: Integer;
  begin
    li := LvScan.Items.Add;
    li.Caption := '';
    li.ImageIndex := Img;
    li.Data := Data;
    for c := 1 to COL_SWPORT do
      if c - 1 <= High(Cells) then
        li.SubItems.Add(Cells[c - 1])
      else
        li.SubItems.Add('');
    FRowAct.Add(Act);
  end;

  procedure AddDev(D: TDevice);
  var
    k: TKnown;
    nm, nt, pt: string;
    sv: TDevServices;
    j: Integer;
  begin
    k := Store.FindKnown(DevKey(D));
    nm := '';
    nt := '';
    if k <> nil then
    begin
      nm := k.Name;
      nt := k.Note;
    end;
    if D.IsSelf then
      nm := IfThen(nm <> '', nm + ' · ', '') + _('máy này')
    else if D.IsGateway and (nm = '') then
      nm := _('Cổng mặc định (gateway)');
    if D.PortsScanned or (Length(D.Ports) > 0) then
      pt := IfThen(Length(D.Ports) = 0, '–', D.PortsText(10))
    else
      pt := '';
    AddRow([D.IpText, nm, D.DisplayName, D.NbGroup, D.Mac, D.Vendor, KindName(D.Kind), pt, D.NbUser, nt,
      IfThen(D.RttMs >= 0, IntToStr(D.RttMs) + ' ms', IfThen(D.Alive, '', OffText)),
      IfThen(multi, NetName(D), ''), SeenText(D), SwPortOf(D.Mac)], Ord(D.Kind) + IfThen(D.Alive, 0, KIND_OFF), D, '');
    if D.IpText = selIp then
      LvScan.Items[LvScan.Items.Count - 1].Selected := True;
    Inc(shown);
    if FExpanded.IndexOf(D.IpText) < 0 then
      Exit;
    sv := DevServiceRows(D);
    for j := 0 to High(sv) do
      AddRow(['', '    ' + sv[j].Lbl, sv[j].Detail], -1, D, sv[j].Act);
  end;

  procedure AddList(L: TList);
  var
    j: Integer;
  begin
    L.Sort(@ScanCmp);
    for j := 0 to L.Count - 1 do
      AddDev(TDevice(L[j]));
  end;

begin
  f := LowerCase(Trim(EFilter.Text));
  selIp := '';
  if (LvScan.Selected <> nil) and (LvScan.Selected.Data <> nil) then
    selIp := TDevice(LvScan.Selected.Data).IpText;
  topIdx := 0;
  if LvScan.TopItem <> nil then
    topIdx := LvScan.TopItem.Index;
  shown := 0;
  nets := TargetNets(FScanTarget);
  multi := Length(nets) > 1;
  if multi <> (LvScan.Columns[COL_NET].Width > 0) then
    LvScan.Columns[COL_NET].Width := IfThen(multi, S(130), 0);
  { cột Cổng switch chỉ hiện khi đã đọc ít nhất một switch (Kho thiết bị › Switch & cổng) }
  if (SwBook <> nil) and (SwBook.Count > 0) <> (LvScan.Columns[COL_SWPORT].Width > 0) then
    LvScan.Columns[COL_SWPORT].Width := IfThen((SwBook <> nil) and (SwBook.Count > 0), S(190), 0);
  GSortCol := FSortCol;
  GSortDesc := FSortDesc;
  GScanWhen := FScanWhen;
  // ghép Offline: bỏ thiết bị đã trả lời lại (cùng khoá MAC / ip:) trong lần quét này
  live := TStringList.Create;
  live.Sorted := True;
  live.Duplicates := dupIgnore;
  all := Copy(FDevs);
  for i := 0 to High(FDevs) do
    if FDevs[i].Alive then
      live.Add(DevKey(FDevs[i]));
  nOff := 0;
  for i := 0 to High(FOffline) do
    if live.IndexOf(DevKey(FOffline[i])) < 0 then
    begin
      SetLength(all, Length(all) + 1);
      all[High(all)] := FOffline[i];
    end;
  live.Free;
  for i := 0 to High(all) do
    if not all[i].Alive then
      Inc(nOff);
  rows := TList.Create;
  LvScan.Items.BeginUpdate;
  try
    LvScan.Items.Clear;
    FRowAct.Clear;
    if not multi then
    begin
      for i := 0 to High(all) do
        if Match(all[i]) then
          rows.Add(all[i]);
      AddList(rows);
    end
    else
      for g := 0 to Length(nets) do   // nhóm cuối (g = Length) = thiết bị ngoài các dải (tên máy…)
      begin
        rows.Clear;
        for i := 0 to High(all) do
        begin
          d := all[i];
          n := NetIndexOf(nets, d.Ip);
          if ((n = g) or (n < 0) and (g = Length(nets))) and Match(d) then
            rows.Add(d);
        end;
        if rows.Count = 0 then
          Continue;
        n := 0;
        for i := 0 to rows.Count - 1 do
          if not TDevice(rows[i]).Alive then
            Inc(n);
        AddRow([IfThen(g < Length(nets), nets[Min(g, High(nets))].Name, _('Khác')),
          CountText(rows.Count - n, n, True)], -1, nil, '');
        AddList(rows);
      end;
  finally
    LvScan.Items.EndUpdate;
    rows.Free;
  end;
  if (topIdx > 0) and (topIdx < LvScan.Items.Count) then
    LvScan.Items[Min(LvScan.Items.Count - 1, topIdx + LvScan.VisibleRowCount - 1)].MakeVisible(False);
  if f <> '' then
    LblCount.Caption := Format(_('%d / %d thiết bị'), [shown, Length(all)])
  else if multi then
    LblCount.Caption := CountText(Length(all) - nOff, nOff) + Format(_(' · %d mạng'), [Length(nets)])
  else
    LblCount.Caption := CountText(Length(all) - nOff, nOff);
  LblDiff.Left := LblCount.Left + LblCount.Canvas.TextWidth(LblCount.Caption) + S(24);
end;

procedure TMainForm.ScanCustomDraw(Sender: TCustomListView; Item: TListItem; SubItem: Integer;
  State: TCustomDrawState; var DefaultDraw: Boolean);
var
  d: TDevice;
  i, worst: Integer;
begin
  DefaultDraw := True;
  d := TDevice(Item.Data);
  Sender.Canvas.Font.Style := [];
  Sender.Canvas.Font.Color := ClrText;
  if d = nil then
  begin
    // dòng tiêu đề nhóm mạng
    Sender.Canvas.Font.Style := [fsBold];
    Sender.Canvas.Font.Color := IfThen(SubItem = COL_IP, ClrPrimary, ClrMuted);
    Exit;
  end;
  if Item.ImageIndex < 0 then
  begin
    // dòng con: dịch vụ / thư mục chia sẻ (mở được → chữ xanh)
    if (SubItem = COL_NAME) and (Item.Index < FRowAct.Count) and (FRowAct[Item.Index] <> '') then
      Sender.Canvas.Font.Color := ClrPrimary
    else
      Sender.Canvas.Font.Color := ClrMuted;
    Exit;
  end;
  if not d.Alive then
  begin
    // Offline / Chưa rõ: cả dòng chữ mờ (tên người dùng đặt vẫn xanh lá nhạt để nhận ra)
    if SubItem = COL_IP then
      Sender.Canvas.Font.Style := [fsBold];
    if SubItem in [COL_NAME, COL_NOTE] then
      Sender.Canvas.Font.Color := HexToColor('#86B89D')   // xanh lá dữ liệu cá nhân, nhạt
    else if SubItem = COL_RTT then
    begin
      Sender.Canvas.Font.Style := [fsBold];
      Sender.Canvas.Font.Color := ClrMuted;
    end
    else
      Sender.Canvas.Font.Color := HexToColor('#9AA4B2');
    Exit;
  end;
  case SubItem of
    COL_IP:
      begin
        Sender.Canvas.Font.Style := [fsBold];
        if FNewKeys.IndexOf(DevKey(d)) >= 0 then
          Sender.Canvas.Font.Color := HexToColor(HexLive)   // lần đầu thấy
        else
          Sender.Canvas.Font.Color := ClrInk;
      end;
    COL_NAME, COL_NOTE:
      Sender.Canvas.Font.Color := HexToColor(HexMy);         // tên / ghi chú người dùng tự đặt – dữ liệu cá nhân
    COL_KIND, COL_RTT, COL_GROUP, COL_USER:
      Sender.Canvas.Font.Color := ClrMuted;
    COL_PORTS:
      begin
        worst := 0;
        for i := 0 to High(d.Ports) do
          worst := Max(worst, PortRisk(d.Ports[i].Port));
        case worst of
          2: Sender.Canvas.Font.Color := ClrDanger;           // giao thức cũ, không mã hóa (Telnet, FTP…)
          1: Sender.Canvas.Font.Color := ClrWarn;             // quản trị từ xa (RDP, SSH, SMB…)
        end;
      end;
  end;
end;

procedure TMainForm.ScanColClick(Sender: TObject; Column: TListColumn);
var
  i: Integer;
begin
  if Column.Index = FSortCol then
    FSortDesc := not FSortDesc
  else
  begin
    FSortCol := Column.Index;
    FSortDesc := False;
  end;
  for i := 0 to LvScan.Columns.Count - 1 do
    if i = FSortCol then
      LvScan.Columns[i].SortIndicator := TSortIndicator(IfThen(FSortDesc, Ord(siDescending), Ord(siAscending)))
    else
      LvScan.Columns[i].SortIndicator := siNone;
  RefreshScanList;
end;

function TMainForm.ActiveScanList: TListView;
begin
  if (ScanNav <> nil) and (ScanNav.ActivePage = PgScanFav) and (Pages.ActivePage = TsScan) then
    Result := LvFav
  else
    Result := LvScan;
end;

function TMainForm.SelDevice: TDevice;
var
  lv: TListView;
begin
  Result := nil;
  lv := ActiveScanList;
  if (lv.Selected <> nil) and (lv.Selected.Data <> nil) then
    Result := TDevice(lv.Selected.Data);
end;

{ thao tác của dòng con đang chọn ('' nếu không phải dòng con) }
function TMainForm.SelRowAct: string;
begin
  Result := '';
  if (ActiveScanList = LvScan) and (LvScan.Selected <> nil) and (LvScan.Selected.ImageIndex < 0) and
    (LvScan.Selected.Index < FRowAct.Count) then
    Result := FRowAct[LvScan.Selected.Index];
end;

procedure TMainForm.ScanSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
begin
  if Selected and DevInfo.Visible then
    DevInfo.ShowDevice(SelDevice, NetNameOf(SelDevice));
end;

procedure TMainForm.SetExpanded(D: TDevice; On: Boolean);
var
  k: Integer;
begin
  if D = nil then
    Exit;
  k := FExpanded.IndexOf(D.IpText);
  if On and (k < 0) and (Length(DevServiceRows(D)) > 0) then
    FExpanded.Add(D.IpText)
  else if not On and (k >= 0) then
    FExpanded.Delete(k)
  else
    Exit;
  RefreshScanList;
end;

procedure TMainForm.ScanListKey(Sender: TObject; var Key: Word; Shift: TShiftState);
var
  d: TDevice;
  i: Integer;
begin
  d := SelDevice;
  if (Key = VK_RIGHT) and (Shift = []) and (d <> nil) then
  begin
    Key := 0;
    SetExpanded(d, True);
  end
  else if (Key = VK_LEFT) and (Shift = []) and (d <> nil) then
  begin
    Key := 0;
    SetExpanded(d, False);
    for i := 0 to LvScan.Items.Count - 1 do
      if (LvScan.Items[i].Data = Pointer(d)) and (LvScan.Items[i].ImageIndex >= 0) then
      begin
        LvScan.Items[i].Selected := True;
        LvScan.Items[i].MakeVisible(False);
        Break;
      end;
  end
  else if (Key = VK_RETURN) and (Shift = []) and (SelRowAct <> '') then
  begin
    Key := 0;
    DevAction(d, SelRowAct);
  end;
end;

procedure TMainForm.ExpandAllClick(Sender: TObject);
var
  i: Integer;
begin
  FExpanded.Clear;
  for i := 0 to High(FDevs) do
    if Length(DevServiceRows(FDevs[i])) > 0 then
      FExpanded.Add(FDevs[i].IpText);
  RefreshScanList;
end;

procedure TMainForm.CollapseAllClick(Sender: TObject);
begin
  FExpanded.Clear;
  RefreshScanList;
end;

procedure TMainForm.MToggleExpand(Sender: TObject);
var
  d: TDevice;
begin
  d := SelDevice;
  if d <> nil then
    SetExpanded(d, FExpanded.IndexOf(d.IpText) < 0);
end;

{ mở dịch vụ / thư mục chia sẻ (dòng con, khung chi tiết) }
procedure TMainForm.DevAction(D: TDevice; const Act: string);
begin
  if (D = nil) or (Act = '') then
    Exit;
  if Copy(Act, 1, 4) = 'url:' then
    OpenURL(Copy(Act, 5, MaxInt))
  else if Act = 'rdp' then
    OpenRdpIp(D.IpText)
  else if Act = 'ssh' then
    OpenSshIp(D.IpText)
  else if Copy(Act, 1, 4) = 'smb:' then
    OpenSmbPath(D.IpText, Copy(Act, 5, MaxInt))
  else if Act = 'cve' then
  begin
    { Chi tiết thiết bị › Lỗ hổng đã công bố → Bảo mật › Lỗ hổng đã công bố }
    Pages.ActivePage := TsAudit;
    AudNav.ActivePage := AudNav.PageAt(2);
    CvePanel.ShowDevice(DevKey(D), D.IpText, D.DisplayName, D.Vendor);
  end;
end;

procedure TMainForm.DetailsToggle(Sender: TObject);
begin
  if DevInfo.Visible then
  begin
    DevInfoClose(nil);
    Exit;
  end;
  // khung chi tiết và tổng quan mạng dùng chung chỗ bên phải – hiện cái này thì ẩn cái kia
  NetSum.Visible := False;
  DevInfo.Visible := True;
  SpNetSum.Visible := True;
  SpNetSum.Left := DevInfo.Left - SpNetSum.Width;
  DevInfo.ShowDevice(SelDevice, NetNameOf(SelDevice));
end;

procedure TMainForm.DevInfoClose(Sender: TObject);
begin
  DevInfo.Visible := False;
  SpNetSum.Visible := NetSum.Visible;
end;

{ ---------- Yêu thích (đánh dấu trong kho thiết bị) ---------- }

procedure TMainForm.RefreshFavList;
var
  i, j, n: Integer;
  k: TKnown;
  d, cur: TDevice;
  it: TListItem;
  ip: TIPv4;
  st, selKey: string;
begin
  selKey := '';
  if (LvFav.Selected <> nil) and (LvFav.Selected.Data <> nil) then
    selKey := DevKey(TDevice(LvFav.Selected.Data));
  FreeDevices(FFavDevs);
  LvFav.Items.BeginUpdate;
  try
    LvFav.Items.Clear;
    n := 0;
    for i := 0 to Store.KnownCount - 1 do
    begin
      k := Store.KnownAt(i);
      if not k.Fav then
        Continue;
      cur := nil;
      for j := 0 to High(FDevs) do
        if DevKey(FDevs[j]) = k.Key then
        begin
          cur := FDevs[j];
          Break;
        end;
      // đã quét hết dải mà không trả lời → Offline
      if (cur = nil) and FOffSure then
        for j := 0 to High(FOffline) do
          if DevKey(FOffline[j]) = k.Key then
          begin
            cur := FOffline[j];
            Break;
          end;
      if cur <> nil then
        d := cur.Clone
      else
      begin
        d := TDevice.Create;
        if StrToIp(k.LastIp, ip) then
          d.Ip := ip;
        d.Mac := k.Mac;
        d.Vendor := k.LastVendor;
        d.HostName := k.LastName;
        d.Kind := TDevKind(EnsureRange(k.Kind, 0, Ord(High(TDevKind))));
        d.RttMs := -1;
        d.Done := True;
      end;
      SetLength(FFavDevs, n + 1);
      FFavDevs[n] := d;
      Inc(n);
      if cur = nil then
        st := _('chưa kiểm tra')
      else if cur.Alive then
        st := _('Đang bật')
      else
        st := 'Offline';  {noi18n}
      it := LvFav.Items.Add;
      it.Caption := '';
      it.ImageIndex := Ord(d.Kind) + IfThen((cur <> nil) and not cur.Alive, KIND_OFF, 0);
      it.Data := d;
      it.SubItems.Add(st);
      it.SubItems.Add(IfThen(k.Name <> '', k.Name, d.DisplayName));
      it.SubItems.Add(k.LastIp);
      it.SubItems.Add(k.Mac);
      it.SubItems.Add(IfThen(k.LastVendor <> '', k.LastVendor, d.Vendor));
      it.SubItems.Add(k.Group);
      it.SubItems.Add(k.Note);
      it.SubItems.Add(IfThen(k.LastSeen > 0, FormatDateTime('dd/mm/yyyy hh:nn', k.LastSeen), ''));
      if k.Key = selKey then
        it.Selected := True;
    end;
  finally
    LvFav.Items.EndUpdate;
  end;
  if n = 0 then
    LblFavCount.Caption := _('Chưa có thiết bị Yêu thích – chuột phải một thiết bị ở Kết quả quét › Thêm vào Yêu thích.')
  else
    LblFavCount.Caption := Format(_('%d thiết bị Yêu thích'), [n]);
  ScanNav.SetCaption(PgScanFav, _('Yêu thích') + IfThen(n > 0, ' (' + IntToStr(n) + ')', ''));
end;

procedure TMainForm.FavCustomDraw(Sender: TCustomListView; Item: TListItem; SubItem: Integer;
  State: TCustomDrawState; var DefaultDraw: Boolean);
begin
  DefaultDraw := True;
  Sender.Canvas.Font.Style := [];
  Sender.Canvas.Font.Color := ClrText;
  case SubItem of
    1:
      if Item.SubItems[0] = _('Đang bật') then
        Sender.Canvas.Font.Color := HexToColor(HexLive)
      else
        Sender.Canvas.Font.Color := ClrMuted;
    2, 6, 7:
      Sender.Canvas.Font.Color := HexToColor(HexMy);   // dữ liệu cá nhân
  end;
end;

procedure TMainForm.ScanNavChange(Sender: TObject);
begin
  if ScanNav.ActivePage = PgScanFav then
    RefreshFavList;
end;

procedure TMainForm.MFav(Sender: TObject);
var
  d: TDevice;
  k: TKnown;
begin
  d := SelDevice;
  if d = nil then
    Exit;
  k := Store.FindKnown(DevKey(d));
  Store.SetFav(DevKey(d), d.IpText, d.Mac, d.Vendor, d.DisplayName, (k = nil) or not k.Fav);
  Store.SaveInventory;
  k := Store.FindKnown(DevKey(d));
  if (k <> nil) and k.Fav then
    SetStatus(Format(_('Đã thêm %s vào Yêu thích.'), [d.IpText]))
  else
    SetStatus(Format(_('Đã bỏ %s khỏi Yêu thích.'), [d.IpText]));
  RefreshFavList;
end;

{ quét lại một / vài địa chỉ ở nền rồi cập nhật đúng các dòng đó (không xoá kết quả đang có) }
procedure TMainForm.StartRescan(const Ips: string);
var
  opt: TScanOptions;
  n: Integer;
  err, blocked: string;
begin
  if (FScanner <> nil) or (FRescan <> nil) or (Trim(Ips) = '') then
    Exit;
  opt := ScanOptsFromSettings;
  opt.Targets := Ips;
  if not TScanner.Validate(opt, n, err) then
    Exit;
  if not CheckScope(opt.Targets, Store.Settings, blocked) then
  begin
    MessageDlg(AppName, Format(_('%s là địa chỉ công cộng (ngoài mạng nội bộ).'), [blocked]) + LineEnding + LineEnding +
      _(ScopeNote), mtWarning, [mbOK], 0);
    Exit;
  end;
  AuditLog('scan', Ips + ' (rescan) ports=' + IfThen(opt.PortSpec = '', 'none', opt.PortSpec));  {noi18n}
  FRescanIps := Ips;
  FRescan := TScanner.Create(opt);
  SetStatus(Format(_('Đang quét lại %s…'), [Ips]));
end;

procedure TMainForm.RescanDone;
var
  res: TDeviceArray;
  i, j, upd: Integer;
  found: Boolean;
  sc: TScanner;
  parts: TStringArray;
  ip: TIPv4;
begin
  sc := FRescan;
  FRescan := nil;
  res := sc.Snapshot;
  sc.Free;
  upd := 0;
  for i := 0 to High(res) do
  begin
    found := False;
    for j := 0 to High(FDevs) do
      if FDevs[j].Ip = res[i].Ip then
      begin
        FDevs[j].Free;
        FDevs[j] := res[i];
        found := True;
        Break;
      end;
    if not found then
    begin
      SetLength(FDevs, Length(FDevs) + 1);
      FDevs[High(FDevs)] := res[i];
    end;
    Inc(upd);
  end;
  // địa chỉ không trả lời: giữ dòng, ghi "không trả lời"
  parts := FRescanIps.Split([',', ' '], TStringSplitOptions.ExcludeEmpty);
  for i := 0 to High(parts) do
    if StrToIp(Trim(parts[i]), ip) then
    begin
      found := False;
      for j := 0 to High(res) do
        if res[j].Ip = ip then
          found := True;
      if not found then
        for j := 0 to High(FDevs) do
          if FDevs[j].Ip = ip then
          begin
            FDevs[j].Alive := False;
            FDevs[j].RttMs := -1;
          end;
    end;
  if Length(res) > 0 then
  begin
    Store.MergeScan(res, Now);
    Store.SaveInventory;
  end;
  RebuildOffline;
  RefreshScanList;
  RefreshFavList;
  if DevInfo.Visible then
    DevInfo.ShowDevice(SelDevice, NetNameOf(SelDevice));
  SetStatus(Format(_('Quét lại xong: %d / %d địa chỉ đang bật.'), [upd, Length(parts)]));
end;

procedure TMainForm.MRescan(Sender: TObject);
begin
  if SelDevice <> nil then
    StartRescan(SelDevice.IpText);
end;

procedure TMainForm.FavCheckClick(Sender: TObject);
var
  i: Integer;
  t: string;
begin
  t := '';
  for i := 0 to Store.KnownCount - 1 do
    if Store.KnownAt(i).Fav and (Store.KnownAt(i).LastIp <> '') then
      t := t + IfThen(t <> '', ', ') + Store.KnownAt(i).LastIp;
  if t = '' then
    Exit;
  if (FScanner <> nil) or (FRescan <> nil) then
  begin
    SetStatus(_('Đang quét – thử lại khi quét xong.'));
    Exit;
  end;
  StartRescan(t);
end;

procedure TMainForm.MOpenTfa(Sender: TObject);
var
  d: TDevice;
  a: string;
begin
  d := SelDevice;
  a := SelRowAct;
  if (d = nil) or (Copy(a, 1, 4) <> 'smb:') or (Copy(a, 5, MaxInt) = '') then
    Exit;
  TfaOpen('\\' + d.IpText + '\' + Copy(a, 5, MaxInt), 'files');  {noi18n}
end;

procedure TMainForm.MCopyName(Sender: TObject);
var
  d: TDevice;
  k: TKnown;
begin
  d := SelDevice;
  if d = nil then
    Exit;
  k := Store.FindKnown(DevKey(d));
  if (k <> nil) and (k.Name <> '') then
    Clipboard.AsText := k.Name
  else
    Clipboard.AsText := d.DisplayName;
end;

procedure TMainForm.MCopyAll(Sender: TObject);
var
  lv: TListView;
  sb: TStringList;
  i, j: Integer;
  t: string;
begin
  lv := ActiveScanList;
  sb := TStringList.Create;
  try
    t := '';
    for j := 1 to lv.Columns.Count - 1 do
      if lv.Columns[j].Width > 0 then
        t := t + IfThen(t <> '', #9) + lv.Columns[j].Caption;
    sb.Add(t);
    for i := 0 to lv.Items.Count - 1 do
    begin
      t := '';
      for j := 0 to lv.Items[i].SubItems.Count - 1 do
        if (j + 1 < lv.Columns.Count) and (lv.Columns[j + 1].Width > 0) then
          t := t + IfThen(j > 0, #9) + lv.Items[i].SubItems[j];
      sb.Add(t);
    end;
    Clipboard.AsText := sb.Text;
    SetStatus(Format(_('Đã sao chép %d dòng – dán vào Excel / Google Sheets.'), [lv.Items.Count]));
  finally
    sb.Free;
  end;
end;

procedure TMainForm.FilterChange(Sender: TObject);
begin
  if Sender = EDevFilter then
    RefreshDevices
  else
    RefreshScanList;
end;

procedure TMainForm.ScanMenuPopup(Sender: TObject);
var
  k: TKnown;
  d: TDevice;
  https: Boolean;
  i: Integer;
  web: Boolean;
begin
  d := SelDevice;
  for i := 0 to ScanMenu.Items.Count - 1 do
    ScanMenu.Items[i].Enabled := d <> nil;
  if d = nil then
    Exit;
  web := False;
  for i := 0 to High(d.Ports) do
    if IsWebPort(d.Ports[i].Port, https) then
      web := True;
  ScanMenu.Items[0].Enabled := web or not d.PortsScanned;
  ScanMenu.Items[1].Enabled := d.HasPort(3389) or not d.PortsScanned;
  ScanMenu.Items[2].Enabled := d.HasPort(22) or not d.PortsScanned;
  ScanMenu.Items[3].Enabled := d.HasPort(445) or d.HasPort(139) or not d.PortsScanned or (Length(d.Shares) > 0);
  MiWake.Enabled := d.Mac <> '';
  MiMacLookup.Enabled := d.Mac <> '';
  MiCopyMac.Enabled := d.Mac <> '';
  MiOpenTfa.Enabled := (Copy(SelRowAct, 1, 4) = 'smb:') and (Length(SelRowAct) > 4);
  MiExpand.Enabled := (ActiveScanList = LvScan) and (Length(DevServiceRows(d)) > 0);
  MiRescan.Enabled := (FScanner = nil) and (FRescan = nil);
  k := Store.FindKnown(DevKey(d));
  if (k <> nil) and k.Fav then
    MiFav.Caption := _('Bỏ khỏi Yêu thích')
  else
    MiFav.Caption := _('Thêm vào Yêu thích');
end;

procedure RunDetached(const Exe: string; const Args: array of string);
var
  p: TProcess;
  a: string;
begin
  p := TProcess.Create(nil);
  try
    p.Executable := Exe;
    for a in Args do
      p.Parameters.Add(a);
    p.Options := [];
    try
      p.Execute;
    except
      on E: Exception do
        MessageDlg(AppName, Format(_('Không mở được %s: %s'), [Exe, E.Message]), mtWarning, [mbOK], 0);
    end;
  finally
    p.Free;   // không chờ – tiến trình vẫn chạy tiếp
  end;
end;

procedure TMainForm.MOpenWeb(Sender: TObject);
var
  d: TDevice;
  i: Integer;
  https: Boolean;
  url: string;
begin
  d := SelDevice;
  if d = nil then
    Exit;
  url := 'http://' + d.IpText + '/';
  for i := 0 to High(d.Ports) do
    if IsWebPort(d.Ports[i].Port, https) then
    begin
      url := IfThen(https, 'https://', 'http://') + d.IpText +
        IfThen((d.Ports[i].Port = 80) or (d.Ports[i].Port = 443), '', ':' + IntToStr(d.Ports[i].Port)) + '/';
      Break;
    end;
  OpenURL(url);
end;

procedure TMainForm.MOpenRdp(Sender: TObject);
begin
  if SelDevice <> nil then
    OpenRdpIp(SelDevice.IpText);
end;

procedure TMainForm.OpenRdpIp(const Ip: string);
var
  f: string;
begin
  {$IFDEF WINDOWS}
  RunDetached('mstsc.exe', ['/v:' + Ip]);
  {$ELSE}
  {$IFDEF DARWIN}
  OpenURL('rdp://full%20address=s:' + Ip);
  {$ELSE}
  f := FindTool('xfreerdp');
  if f = '' then
    f := FindTool('remmina');
  if f = '' then
    MessageDlg(AppName, _('Chưa có trình Remote Desktop (cài xfreerdp hoặc Remmina).'), mtInformation, [mbOK], 0)
  else if Pos('remmina', f) > 0 then
    RunDetached(f, ['-c', 'rdp://' + Ip])
  else
    RunDetached(f, ['/v:' + Ip]);
  {$ENDIF}
  {$ENDIF}
end;

procedure TMainForm.MOpenSsh(Sender: TObject);
begin
  if SelDevice <> nil then
    OpenSshIp(SelDevice.IpText);
end;

procedure TMainForm.OpenSshIp(const Ip: string);
var
  t: string;
begin
  {$IFDEF WINDOWS}
  RunDetached('cmd.exe', ['/c', 'start', 'ssh', Ip]);
  {$ELSE}
  {$IFDEF DARWIN}
  OpenURL('ssh://' + Ip);
  {$ELSE}
  t := FindTool('x-terminal-emulator');
  if t = '' then
    t := FindTool('gnome-terminal');
  if t = '' then
    t := FindTool('xterm');
  if t = '' then
    MessageDlg(AppName, 'ssh ' + Ip, mtInformation, [mbOK], 0)
  else
    RunDetached(t, ['-e', 'ssh ' + Ip]);
  {$ENDIF}
  {$ENDIF}
end;

procedure TMainForm.MOpenSmb(Sender: TObject);
var
  a: string;
begin
  if SelDevice = nil then
    Exit;
  a := SelRowAct;
  if Copy(a, 1, 4) = 'smb:' then
    OpenSmbPath(SelDevice.IpText, Copy(a, 5, MaxInt))
  else
    OpenSmbPath(SelDevice.IpText, '');
end;

procedure TMainForm.OpenSmbPath(const Ip, Share: string);
begin
  {$IFDEF WINDOWS}
  OpenDocument('\\' + Ip + '\' + Share);
  {$ELSE}
  OpenURL('smb://' + Ip + '/' + Share);
  {$ENDIF}
end;

procedure TMainForm.MPortScan(Sender: TObject);
var
  d: TDevice;
begin
  d := SelDevice;
  if d = nil then
    Exit;
  Pages.ActivePage := TsTools;
  ToolNav.ActivePage := ToolNav.PageAt(1);
  EPortHost.Text := d.IpText;
  EPortList.Text := 'common';  {noi18n}
  PortToolClick(nil);
end;

procedure TMainForm.MPingHost(Sender: TObject);
var
  d: TDevice;
begin
  d := SelDevice;
  if d = nil then
    Exit;
  Pages.ActivePage := TsTools;
  ToolNav.ActivePage := ToolNav.PageAt(0);
  EPingHost.Text := d.IpText;
  StopTool;
  PingClick(nil);
end;

procedure TMainForm.MacKey(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key = VK_RETURN then
  begin
    Key := 0;
    MacLookupClick(nil);
  end;
end;

procedure TMainForm.MacPasteClick(Sender: TObject);
var
  txt: string;
begin
  txt := Clipboard.AsText;
  if Trim(txt) = '' then
    Exit;
  EMacLookup.Text := Copy(StringReplace(StringReplace(Trim(txt), #13, ' ', [rfReplaceAll]), #10, ' ', [rfReplaceAll]), 1, 20000);
  MacLookupClick(nil);
end;

procedure TMainForm.MacLookupClick(Sender: TObject);
var
  macs, sl: TStringList;
  q, seen, nm: string;
  i, n: Integer;
  k: TKnown;
begin
  q := Trim(EMacLookup.Text);
  if q = '' then
    Exit;
  sl := TStringList.Create;
  macs := ExtractMacs(q);
  try
    if macs.Count > 0 then
    begin
      if macs.Count > 1 then
        sl.Add(Format(_('%d địa chỉ'), [macs.Count]));
      for i := 0 to Min(macs.Count, 300) - 1 do
      begin
        if sl.Count > 0 then
          sl.Add('');
        sl.Add(MacInfoText(macs[i]));
        seen := MacSeenText(macs[i], FDevs);
        if seen <> '' then
          sl.Add(seen)
        else if Length(macs[i]) = 17 then
          sl.Add('  ' + _('Chưa thấy trong lần quét hay Kho thiết bị.'));
      end;
    end
    else
    begin
      { không có MAC → tìm thiết bị theo tên hãng }
      n := 0;
      sl.Add(Format(_('Thiết bị của hãng "%s":'), [q]));
      for i := 0 to High(FDevs) do
        if (FDevs[i].Vendor <> '') and (Pos(LowerCase(q), LowerCase(FDevs[i].Vendor)) > 0) then
        begin
          sl.Add('  ' + _('Đang bật: ') + FDevs[i].IpText + '  ' + FDevs[i].Mac + '  ·  ' + FDevs[i].Vendor +
            IfThen(FDevs[i].DisplayName <> '', '  ·  ' + FDevs[i].DisplayName, ''));
          Inc(n);
        end;
      Store.Lock;
      try
        for i := 0 to Store.KnownCount - 1 do
        begin
          k := Store.KnownAt(i);
          if (k.LastVendor = '') or (Pos(LowerCase(q), LowerCase(k.LastVendor)) = 0) then
            Continue;
          nm := k.Name;
          if nm = '' then
            nm := k.LastName;
          sl.Add('  ' + _('Trong kho: ') + k.Mac + '  ·  ' + k.LastVendor + '  ·  IP ' + k.LastIp +   {noi18n}
            IfThen(nm <> '', '  ·  ' + nm, ''));
          Inc(n);
        end;
      finally
        Store.Unlock;
      end;
      if n = 0 then
        sl.Add('  ' + _('Không có thiết bị nào. Nhập MAC (VD AA:BB:CC:DD:EE:FF) hoặc một phần tên hãng.'));
    end;
    MMacLookup.Lines.Text := sl.Text;
    MMacLookup.SelStart := 0;
  finally
    macs.Free;
    sl.Free;
  end;
end;

procedure TMainForm.MLookupMac(Sender: TObject);
var
  d: TDevice;
begin
  d := SelDevice;
  if (d = nil) or (d.Mac = '') then
    Exit;
  Pages.ActivePage := TsTools;
  ToolNav.ActivePage := PgMac;
  EMacLookup.Text := d.Mac;
  MacLookupClick(nil);
end;

procedure TMainForm.OpenLabels(const Devs: TLabelDevs; const Checked: array of Boolean; Kind: TLabelKind);
var
  msg: string;
begin
  if (Kind = lkDevice) and (Length(Devs) = 0) then
  begin
    MessageDlg(AppName, _('Chưa có thiết bị nào – quét mạng trước, hoặc chọn In nhãn cáp.'), mtInformation, [mbOK], 0);
    Kind := lkCable;
  end;
  if ShowLabelsDialog(Self, Devs, Checked, Kind, msg) then
    SetStatus(msg);
end;

procedure TMainForm.MLabels(Sender: TObject);
var
  d: TDevice;
  ld: TLabelDevs;
  ck: array of Boolean;
  i: Integer;
begin
  d := SelDevice;
  ld := nil;
  ck := nil;
  SetLength(ld, Length(FDevs));
  SetLength(ck, Length(FDevs));
  for i := 0 to High(FDevs) do
  begin
    ld[i] := LabelDevOf(FDevs[i]);
    ck[i] := (d = nil) or (FDevs[i] = d);
  end;
  OpenLabels(ld, ck, lkDevice);
end;

procedure TMainForm.DevLabelsClick(Sender: TObject);
var
  ld: TLabelDevs;
  ck: array of Boolean;
  i, n: Integer;
  k: TKnown;
  anySel: Boolean;
begin
  ld := nil;
  ck := nil;
  anySel := LvDev.SelCount > 0;
  n := 0;
  for i := 0 to LvDev.Items.Count - 1 do
    if LvDev.Items[i].Data <> nil then
    begin
      k := TKnown(LvDev.Items[i].Data);
      SetLength(ld, n + 1);
      SetLength(ck, n + 1);
      ld[n] := Default(TLabelDev);
      ld[n].Name := IfThen(k.Name <> '', k.Name, IfThen(k.LastName <> '', k.LastName, k.LastIp));
      ld[n].Ip := k.LastIp;
      ld[n].Mac := k.Mac;
      ld[n].Vendor := k.LastVendor;
      ld[n].Location := SwPortOf(k.Mac);
      ck[n] := not anySel or LvDev.Items[i].Selected;
      Inc(n);
    end;
  OpenLabels(ld, ck, lkDevice);
end;

procedure TMainForm.MFreeIp(Sender: TObject);
var
  d: TDevice;
  v: string;
begin
  d := SelDevice;
  if d = nil then
    Exit;
  v := PickFreeIp(Self, IpToStr(d.Ip), EnvUtf8('TNK_DEMO') <> '');
  if v <> '' then
  begin
    Pages.ActivePage := TsDevices;
    DevNav.ActivePage := DevNav.PageAt(3);
    IpamPanel.SelectIp(v);
    SetStatus(Format(_('Đã chép %s – dán vào thiết bị cần đặt IP tĩnh.'), [v]));
  end;
end;

procedure TMainForm.MWake(Sender: TObject);
var
  d: TDevice;
begin
  d := SelDevice;
  if (d = nil) or (d.Mac = '') then
    Exit;
  if SendWol(d.Mac) then
  begin
    AuditLog('wol', d.Mac + ' ' + d.IpText);
    SetStatus(Format(_('Đã gửi gói Wake-on-LAN tới %s.'), [d.Mac]));
  end;
end;

procedure TMainForm.EditDevice(const Key, Ip, Mac, Vendor, Host: string);
var
  k: TKnown;
  nm, grp, note: string;
  appr: Boolean;
  gl: TStringList;
begin
  k := Store.FindKnown(Key);
  nm := '';
  grp := '';
  note := '';
  appr := False;
  if k <> nil then
  begin
    nm := k.Name;
    grp := k.Group;
    note := k.Note;
    appr := k.Approved;
  end;
  gl := GroupList;
  try
    if not EditDeviceInfo(Self, Ip + IfThen(Host <> '', ' · ' + Host, ''),
      IfThen(Mac <> '', 'MAC ' + Mac, _('Không có MAC (khác mạng LAN) – nhận theo địa chỉ IP')) +
      IfThen(Vendor <> '', ' · ' + Vendor, ''), nm, grp, note, appr, gl) then
      Exit;
  finally
    gl.Free;
  end;
  Store.SetUserInfo(Key, nm, note, grp, appr);
  Store.SaveInventory;
  RefreshScanList;
  RefreshDevices;
end;

procedure TMainForm.MRename(Sender: TObject);
var
  d: TDevice;
begin
  d := SelDevice;
  if d <> nil then
    EditDevice(DevKey(d), d.IpText, d.Mac, d.Vendor, d.DisplayName);
end;

procedure TMainForm.ScanDblClick(Sender: TObject);
var
  lv: TListView;
begin
  lv := ActiveScanList;
  if (lv.Selected = nil) or (lv.Selected.Data = nil) then
    Exit;                                   // dòng tiêu đề nhóm mạng
  if (lv = LvScan) and (lv.Selected.ImageIndex < 0) then
    DevAction(SelDevice, SelRowAct)         // dòng con: mở dịch vụ / thư mục chia sẻ
  else
    MRename(nil);
end;

procedure TMainForm.MCopyIp(Sender: TObject);
begin
  if SelDevice <> nil then
    Clipboard.AsText := SelDevice.IpText;
end;

procedure TMainForm.MCopyMac(Sender: TObject);
begin
  if SelDevice <> nil then
    Clipboard.AsText := SelDevice.Mac;
end;

procedure TMainForm.MCopyRow(Sender: TObject);
var
  it: TListItem;
  i: Integer;
  t: string;
begin
  it := LvScan.Selected;
  if it = nil then
    Exit;
  t := '';
  for i := 0 to it.SubItems.Count - 1 do
  begin
    if i > 0 then
      t := t + #9;
    t := t + it.SubItems[i];
  end;
  Clipboard.AsText := t;
end;

procedure TMainForm.ExportClick(Sender: TObject);
begin
  OpenExport(EF_HTML);
end;

procedure TMainForm.OpenExport(Fmt: Integer);
var
  mj, msg: string;
begin
  if Length(FDevs) = 0 then
  begin
    MessageDlg(AppName, _('Chưa có kết quả quét để xuất.'), mtInformation, [mbOK], 0);
    Exit;
  end;
  mj := '';
  if MapPanel.Map.Count > 0 then
    mj := MapPanel.Map.ToJson;
  if ShowExportDialog(Self, FScanTarget, FScanWhen, FDevs, FDiff, AuditPanel.Findings, mj,
    AiSummary(FDevs, FDiff, AuditPanel.Findings, FScanTarget, FScanWhen), FRoutes, msg, Fmt) and (msg <> '') then
    SetStatus(msg);
end;

{ Mạng của máy này: tất cả mạng thật (bỏ card ảo / VPN) · thêm cả card ảo · @local · từng card }
procedure TMainForm.LocalNetsClick(Sender: TObject);
var
  ifs: TNetIfaceArray;
  real, all: TStringArray;
  ic: array of string;
  i: Integer;
  p: TPoint;
  nm: string;

  procedure Add(const Cap, Target, AIcon: string);
  var
    mi: TMenuItem;
  begin
    mi := TMenuItem.Create(NetsMenu);
    mi.Caption := Cap;
    if Target <> '' then
    begin
      mi.Tag := FNetChoices.Add(Target);
      mi.OnClick := @NetPick;
    end
    else
      mi.Enabled := False;
    NetsMenu.Items.Add(mi);
    SetLength(ic, Length(ic) + 1);
    ic[High(ic)] := AIcon;
  end;

begin
  NetsMenu.Items.Clear;
  FNetChoices.Clear;
  ic := nil;
  real := LocalSubnets(0);
  all := LocalSubnets(0, True);
  if Length(real) = 0 then
    Add(_('Không tìm thấy card mạng có địa chỉ IPv4.'), '', 'circle-help')
  else
    Add(Format(_('Tất cả mạng của máy này (%d): %s'), [Length(real), String.Join(', ', real)]), String.Join(', ', real),
      'laptop');
  if Length(all) > Length(real) then
    Add(Format(_('Thêm cả card ảo / VPN (%d): %s'), [Length(all), String.Join(', ', all)]), String.Join(', ', all), 'box');
  Add(_('@local – tự theo mạng đang dùng (lịch quét, đổi Wi-Fi / DHCP)'), '@local', 'refresh-cw');  {noi18n}
  ifs := nil;
  if EnvUtf8('TNK_DEMO') <> '1' then
    ifs := ListIfaces;
  if Length(ifs) > 0 then
  begin
    NetsMenu.Items.Add(NewLine);
    SetLength(ic, Length(ic) + 1);
    ic[High(ic)] := '';
  end;
  for i := 0 to High(ifs) do
  begin
    nm := IfThen(ifs[i].Desc <> '', ifs[i].Desc, ifs[i].Name);
    Add(IfaceSubnet(ifs[i]) + '   ' + nm + IfThen(IfaceIsVirtual(ifs[i]), ' · ' + _('card ảo / VPN')),
      IfaceSubnet(ifs[i]), IfThen(IfaceIsVirtual(ifs[i]), 'box', 'network'));
  end;
  NetsMenu.SetIcons(ic);
  p := BtnLocalNets.ClientToScreen(Point(0, BtnLocalNets.Height));
  NetsMenu.PopUp(p.X, p.Y);
end;

procedure TMainForm.NetPick(Sender: TObject);
var
  k: Integer;
begin
  k := (Sender as TMenuItem).Tag;
  if (k >= 0) and (k < FNetChoices.Count) then
    CTarget.Text := FNetChoices[k];
  SetStatus(Format(_('Dải quét: %s – bấm QUÉT để bắt đầu'), [ExpandLocalTargets(CTarget.Text)]));
end;

procedure TMainForm.Net24Click(Sender: TObject);
begin
  CTarget.Text := ToSlash24(CTarget.Text);
  SetStatus(Format(_('Dải quét: %s – bấm QUÉT để bắt đầu'), [ExpandLocalTargets(CTarget.Text)]));
end;

procedure TMainForm.IfacesClick(Sender: TObject);
begin
  Pages.ActivePage := TsHost;
  HostPanel.ShowPage(1);
  if HostPanel.Host = nil then
    HostPanel.RefreshHost;
end;

{ ---------- kho thiết bị ---------- }

procedure TMainForm.RefreshDevices;
var
  i, n, online: Integer;
  k: TKnown;
  it: TListItem;
  f: string;
  on_: Boolean;
  j: Integer;
begin
  f := LowerCase(Trim(EDevFilter.Text));
  n := 0;
  online := 0;
  LvDev.Items.BeginUpdate;
  try
    LvDev.Items.Clear;
    for i := 0 to Store.KnownCount - 1 do
    begin
      k := Store.KnownAt(i);
      if not FilterMatch(f, [k.Name, k.LastName, k.LastIp, k.Mac, k.LastVendor, k.Group, k.Note]) then
        Continue;
      on_ := False;
      for j := 0 to High(FDevs) do
        if DevKey(FDevs[j]) = k.Key then
        begin
          on_ := True;
          Break;
        end;
      if on_ then
        Inc(online);
      it := LvDev.Items.Add;
      // có kết quả quét mà thiết bị không trong đó → biểu tượng xám (Offline)
      it.ImageIndex := EnsureRange(k.Kind, 0, Ord(High(TDevKind))) + IfThen((Length(FDevs) > 0) and not on_, KIND_OFF, 0);
      it.Data := k;
      it.SubItems.Add(IfThen(k.Name <> '', k.Name, k.LastName));
      it.SubItems.Add(k.LastIp);
      it.SubItems.Add(k.Mac);
      it.SubItems.Add(k.LastVendor);
      it.SubItems.Add(k.Group);
      it.SubItems.Add(StringReplace(k.Note, LineEnding, ' · ', [rfReplaceAll]));
      it.SubItems.Add(IfThen(k.FirstSeen > 0, FormatDateTime('dd"/"mm"/"yyyy', k.FirstSeen), ''));
      it.SubItems.Add(IfThen(k.LastSeen > 0, FormatDateTime('dd"/"mm"/"yyyy hh:nn', k.LastSeen), ''));
      if on_ then
        it.SubItems.Add(_('Đang bật'))
      else if not k.Approved then
        it.SubItems.Add(_('Chưa duyệt'))
      else
        it.SubItems.Add('');
      Inc(n);
    end;
  finally
    LvDev.Items.EndUpdate;
  end;
  LblDevCount.Caption := Format(_('%d thiết bị trong kho'), [Store.KnownCount]) +
    IfThen(Length(FDevs) > 0, ' · ' + Format(_('%d đang bật'), [online]), '');
end;

procedure TMainForm.DevCustomDraw(Sender: TCustomListView; Item: TListItem; SubItem: Integer;
  State: TCustomDrawState; var DefaultDraw: Boolean);
var
  k: TKnown;
begin
  DefaultDraw := True;
  k := TKnown(Item.Data);
  Sender.Canvas.Font.Style := [];
  Sender.Canvas.Font.Color := ClrText;
  if k = nil then
    Exit;
  case SubItem of
    1:
      if k.Name <> '' then
      begin
        Sender.Canvas.Font.Color := HexToColor(HexMy);
        Sender.Canvas.Font.Style := [fsBold];
      end;
    5, 6:
      Sender.Canvas.Font.Color := HexToColor(HexMy);
    9:
      if Item.SubItems[8] = _('Đang bật') then
        Sender.Canvas.Font.Color := ClrOk
      else
        Sender.Canvas.Font.Color := ClrWarn;
  end;
end;

function TMainForm.GroupList: TStringList;
var
  i: Integer;
begin
  Result := TStringList.Create;
  Result.Sorted := True;
  Result.Duplicates := dupIgnore;
  for i := 0 to Store.KnownCount - 1 do
    if Store.KnownAt(i).Group <> '' then
      Result.Add(Store.KnownAt(i).Group);
end;

procedure TMainForm.DevEditClick(Sender: TObject);
var
  k: TKnown;
begin
  if (LvDev.Selected = nil) or (LvDev.Selected.Data = nil) then
    Exit;
  k := TKnown(LvDev.Selected.Data);
  EditDevice(k.Key, k.LastIp, k.Mac, k.LastVendor, k.LastName);
end;

procedure TMainForm.DevDblClick(Sender: TObject);
begin
  DevEditClick(nil);
end;

procedure TMainForm.DevDeleteClick(Sender: TObject);
var
  k: TKnown;
begin
  if (LvDev.Selected = nil) or (LvDev.Selected.Data = nil) then
    Exit;
  k := TKnown(LvDev.Selected.Data);
  if MessageDlg(AppName, Format(_('Xóa "%s" khỏi kho thiết bị? Tên và ghi chú đã đặt sẽ mất.'),
    [IfThen(k.Name <> '', k.Name, k.LastIp)]), mtConfirmation, [mbYes, mbNo], 0) <> mrYes then
    Exit;
  Store.DeleteKnown(k.Key);
  Store.SaveInventory;
  RefreshDevices;
  RefreshScanList;
end;

procedure TMainForm.DevExportClick(Sender: TObject);
var
  dlg: TSaveDialog;
begin
  dlg := TSaveDialog.Create(Self);
  try
    dlg.Filter := 'CSV (*.csv)|*.csv';  {noi18n}
    dlg.DefaultExt := 'csv';  {noi18n}
    dlg.FileName := 'tNetKit-' + _('kho-thiet-bi') + '.csv';  {noi18n}
    dlg.Options := dlg.Options + [ofOverwritePrompt];
    if not dlg.Execute then
      Exit;
    ExportInventoryCsv(dlg.FileName);
    SetStatus(_('Đã xuất: ') + dlg.FileName);
  finally
    dlg.Free;
  end;
end;

{ nhập kho từ CSV (cùng dạng xuất ra – sửa tên / nhóm / ghi chú / duyệt hàng loạt bằng Excel rồi nhập lại) }
procedure TMainForm.DevImportClick(Sender: TObject);
var
  dlg: TOpenDialog;
  a, u: Integer;
  err: string;
begin
  dlg := TOpenDialog.Create(Self);
  try
    dlg.Filter := 'CSV (*.csv)|*.csv';  {noi18n}
    if not dlg.Execute then
      Exit;
    if not ImportInventoryCsv(dlg.FileName, a, u, err) then
      MessageDlg(AppName, err, mtWarning, [mbOK], 0)
    else
    begin
      AuditLog('inventory-import', dlg.FileName);
      RefreshDevices;
      SetStatus(Format(_('Đã nhập: %d thêm mới, %d cập nhật.'), [a, u]));
    end;
  finally
    dlg.Free;
  end;
end;

{ ---------- công cụ ---------- }

procedure TMainForm.StopTool;
begin
  if FTool <> nil then
  begin
    FTool.Stop := True;
    FreeAndNil(FTool);
  end;
  BtnPing.Caption := _('Ping');
  BtnPing.Icon := 'play';
  BtnPing.Kind := bkPrimary;
  BtnPortScan.Caption := _('Quét');
  BtnPortScan.Icon := 'play';
  BtnPortScan.Kind := bkPrimary;
end;

procedure TMainForm.PingClick(Sender: TObject);
begin
  if (FTool <> nil) and (FTool.Kind = tkPing) and not FTool.Finished then
  begin
    FTool.Stop := True;
    Exit;
  end;
  StopTool;
  if Trim(EPingHost.Text) = '' then
    Exit;
  MPing.Clear;
  FTool := TToolTask.Create(tkPing, Trim(EPingHost.Text));
  FTool.Count := 0;   // liên tục tới khi bấm Dừng
  FTool.Start;
  BtnPing.Caption := _('Dừng');
  BtnPing.Icon := 'square';
  BtnPing.Kind := bkWarn;
end;

procedure TMainForm.PortToolClick(Sender: TObject);
var
  ports: TPortArray;
  err, blocked: string;
  ip: TIPv4;
begin
  if (FTool <> nil) and (FTool.Kind = tkPorts) and not FTool.Finished then
  begin
    FTool.Stop := True;
    Exit;
  end;
  StopTool;
  if Trim(EPortHost.Text) = '' then
    Exit;
  if not ParsePorts(EPortList.Text, ports, err) then
  begin
    MessageDlg(AppName, _('Không hiểu dải / cổng: ') + err, mtWarning, [mbOK], 0);
    Exit;
  end;
  if ResolveHost(Trim(EPortHost.Text), ip) and not CheckScope(IpToStr(ip), Store.Settings, blocked) then
  begin
    MessageDlg(AppName, Format(_('%s là địa chỉ công cộng (ngoài mạng nội bộ).'), [blocked]) + LineEnding + LineEnding +
      _(ScopeNote), mtWarning, [mbOK], 0);
    Exit;
  end;
  AuditLog('ports', Trim(EPortHost.Text) + ' ' + EPortList.Text);
  MPorts.Clear;
  FTool := TToolTask.Create(tkPorts, Trim(EPortHost.Text));
  FTool.Ports := ports;
  FTool.Banners := XPortBanner.Checked;
  FTool.Start;
  BtnPortScan.Caption := _('Dừng');
  BtnPortScan.Icon := 'square';
  BtnPortScan.Kind := bkWarn;
end;

procedure TMainForm.SubnetClick(Sender: TObject);
var
  inf: TSubnetInfo;
  err: string;

  procedure L(const K, V: string);
  var
    k_: string;
  begin
    k_ := K;
    while Length(UTF8Decode(k_)) < 22 do
      k_ := k_ + ' ';
    MSubnet.Lines.Add(k_ + ' ' + V);
  end;

begin
  MSubnet.Clear;
  if not CalcSubnet(ESubnet.Text, inf, err) then
  begin
    MSubnet.Lines.Add(_('Không hiểu địa chỉ / mặt nạ: ') + err);
    Exit;
  end;
  L(_('Địa chỉ'), IpToStr(inf.Ip));
  L(_('Mặt nạ mạng'), IpToStr(inf.Mask) + ' (/' + IntToStr(inf.Prefix) + ')');
  L('Wildcard', IpToStr(inf.Wildcard));  {noi18n}
  L(_('Địa chỉ mạng'), IpToStr(inf.Network));
  L('Broadcast', IpToStr(inf.Broadcast));  {noi18n}
  L(_('Dải máy'), IpToStr(inf.First) + ' – ' + IpToStr(inf.Last));
  L(_('Số máy'), IntToStr(inf.Hosts));
  L(_('Lớp'), inf.IpClass + IfThen(inf.IsPrivate, ' · ' + _('dải nội bộ'), ''));
  MSubnet.Lines.Add('');
  MSubnet.Lines.Add(_('Dùng làm dải quét:') + ' ' + IpToStr(inf.Network) + '/' + IntToStr(inf.Prefix));
end;

function TMainForm.WolMacText: string;
begin
  Result := Trim(EWolMac.Text);
end;

function TMainForm.WolBcastText: string;
begin
  Result := Trim(EWolBcast.Text);
end;

procedure TMainForm.WolLog(const S: string);
begin
  MWol.Lines.Add(S);
end;

procedure TMainForm.WolClick(Sender: TObject);
var
  b: TIPv4;
begin
  if Trim(EWolBcast.Text) = '' then
    b := $FFFFFFFF
  else if not StrToIp(EWolBcast.Text, b) then
  begin
    MWol.Lines.Add(_('Địa chỉ broadcast không hợp lệ.'));
    Exit;
  end;
  if SendWol(EWolMac.Text, b) then
  begin
    AuditLog('wol', NormMac(EWolMac.Text));
    MWol.Lines.Add(FormatDateTime('hh:nn:ss', Now) + '  ' + Format(_('Đã gửi gói Wake-on-LAN tới %s.'),
      [NormMac(EWolMac.Text)]));
  end
  else
    MWol.Lines.Add(_('MAC không hợp lệ hoặc không gửi được.'));
end;

{ ---------- lịch sử ---------- }

procedure TMainForm.RefreshHistory;
var
  i: Integer;
  it: TListItem;
begin
  FHist := ListHistory;
  LvHist.Items.BeginUpdate;
  try
    LvHist.Items.Clear;
    for i := 0 to High(FHist) do
    begin
      it := LvHist.Items.Add;
      it.Caption := FormatDateTime('dd"/"mm"/"yyyy hh:nn', FHist[i].When);
      it.SubItems.Add(FHist[i].Target);
      it.SubItems.Add(IntToStr(FHist[i].Alive));
      it.Data := Pointer(PtrInt(i));
    end;
  finally
    LvHist.Items.EndUpdate;
  end;
  LvDiff.Items.Clear;
  LblHist.Caption := Format(_('%d lần quét đã lưu'), [Length(FHist)]);
end;

procedure TMainForm.HistSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
var
  i, j: Integer;
  a, b: TDeviceArray;
  t: string;
  w: TDateTime;
  d: TDiffArray;
  it: TListItem;
begin
  if not Selected or (Item = nil) then
    Exit;
  i := PtrInt(Item.Data);
  LvDiff.Items.Clear;
  // lần trước cùng dải (danh sách mới nhất trước → tìm phía sau)
  b := LoadScan(FHist[i].FileName, t, w);
  a := nil;
  for j := i + 1 to High(FHist) do
    if FHist[j].Target = FHist[i].Target then
    begin
      a := LoadScan(FHist[j].FileName, t, w);
      Break;
    end;
  try
    if a = nil then
    begin
      it := LvDiff.Items.Add;
      it.Caption := _('Lần quét đầu tiên của dải này');
      Exit;
    end;
    d := DiffScans(a, b);
    LvDiff.Items.BeginUpdate;
    try
      for j := 0 to High(d) do
      begin
        it := LvDiff.Items.Add;
        it.Caption := DiffKindName(d[j].Kind);
        it.SubItems.Add(d[j].Ip);
        it.SubItems.Add(d[j].Name);
        it.SubItems.Add(d[j].Detail);
      end;
      if Length(d) = 0 then
        LvDiff.Items.Add.Caption := _('Không có thay đổi.');
    finally
      LvDiff.Items.EndUpdate;
    end;
  finally
    FreeDevices(a);
    FreeDevices(b);
  end;
end;

procedure TMainForm.HistOpenClick(Sender: TObject);
var
  i: Integer;
  t: string;
  w: TDateTime;
begin
  if (LvHist.Selected = nil) or (FScanner <> nil) then
    Exit;
  i := PtrInt(LvHist.Selected.Data);
  FreeDevices(FDevs);
  FDevs := LoadScan(FHist[i].FileName, t, w);
  FRoutes := LoadScanRoutes(FHist[i].FileName);
  FScanTarget := t;
  FScanWhen := w;
  FNewKeys.Clear;
  FDiff := nil;
  LblDiff.Caption := '';
  FLive := False;   // xem lại một lần quét đã lưu: chỉ những gì lần đó thấy
  FOffSure := True;
  RebuildOffline;
  RefreshScanList;
  Pages.ActivePage := TsScan;
  SetStatus(Format(_('Kết quả quét lúc %s (%s)'), [FormatDateTime('dd"/"mm"/"yyyy hh:nn', w), t]));
end;

procedure TMainForm.HistReportClick(Sender: TObject);
var
  i, j: Integer;
  a, b: TDeviceArray;
  t: string;
  w, w2: TDateTime;
  d: TDiffArray;
  fn: string;
begin
  if LvHist.Selected = nil then
    Exit;
  i := PtrInt(LvHist.Selected.Data);
  b := LoadScan(FHist[i].FileName, t, w);
  a := nil;
  for j := i + 1 to High(FHist) do
    if FHist[j].Target = FHist[i].Target then
    begin
      a := LoadScan(FHist[j].FileName, t, w2);
      Break;
    end;
  try
    d := nil;
    if a <> nil then
      d := DiffScans(a, b);
    fn := ChangeFileExt(FHist[i].FileName, '.html');
    ExportReportHtml(fn, FHist[i].Target, w, b, d, Store.Settings.ReportClean, Store.Settings.ReportOrg,
      Store.Settings.ReportAuthor);
    OpenDocument(fn);
  finally
    FreeDevices(a);
    FreeDevices(b);
  end;
end;

procedure TMainForm.HistDeleteClick(Sender: TObject);
var
  i: Integer;
begin
  if LvHist.Selected = nil then
    Exit;
  i := PtrInt(LvHist.Selected.Data);
  if MessageDlg(AppName, _('Xóa lần quét này khỏi lịch sử?'), mtConfirmation, [mbYes, mbNo], 0) <> mrYes then
    Exit;
  DeleteFile(FHist[i].FileName);
  DeleteFile(ChangeFileExt(FHist[i].FileName, '.html'));
  RefreshHistory;
end;

procedure TMainForm.HistFolderClick(Sender: TObject);
begin
  ForceDirectories(Store.HistoryDir);
  OpenDocument(Store.HistoryDir);
end;

{ ---------- cài đặt ---------- }

procedure TMainForm.LoadLangZoomUI;
var
  i: Integer;
begin
  case Store.Settings.Lang of
    'vi': CLang.ItemIndex := 1;
    'en': CLang.ItemIndex := 2;
  else
    CLang.ItemIndex := 0;
  end;
  CZoom.ItemIndex := 2;
  for i := 0 to High(UI_ZOOMS) do
    if UI_ZOOMS[i] = Store.Settings.Zoom then
      CZoom.ItemIndex := i;
end;

procedure TMainForm.LoadSettingsUI;
var
  st: TSettings;
begin
  st := Store.Settings;
  LoadLangZoomUI;
  XPromo.Checked := st.ShowPromo;
  XAutoUpd.Checked := st.AutoUpdate;
  XAutoInst.Checked := st.AutoInstall;
  EProxy.Text := st.Proxy;
  SThreads.Value := st.Threads;
  STimeout.Value := st.TimeoutMs;
  SHistDays.Value := st.HistoryDays;
  XResolve.Checked := st.Resolve;
  XNetBios.Checked := st.NetBios;
  XBanners.Checked := st.Banners;
  XTrace.Checked := st.TraceRoutes;
  XSaveHist.Checked := st.SaveHistory;
  XAllowPublic.Checked := st.AllowPublic;
  EExtraScope.Text := st.ExtraScope;
  case LowerCase(st.PortSpec) of
    '': CPorts.ItemIndex := 0;
    'quick': CPorts.ItemIndex := 1;
    'common': CPorts.ItemIndex := 2;
    'all': CPorts.ItemIndex := 3;
  else
    begin
      CPorts.Items.Add(_('Tùy chọn: ') + st.PortSpec);
      CPorts.ItemIndex := 4;
    end;
  end;
  UpdateProxy := st.Proxy;
  XAlertOn.Checked := st.AlertOn;
  XAlertNew.Checked := st.AlertNew;
  XAlertArp.Checked := st.AlertArp;
  XAlertPorts.Checked := st.AlertPorts;
  XAlertGone.Checked := st.AlertGone;
  XNetRecord.Checked := st.NetRecord;
  SNetAlertMbps.Value := st.NetAlertMbps;
  SNetAlertMin.Value := st.NetAlertMin;
  XNetAlertNew.Checked := st.NetAlertNew;
  ETgToken.Text := Unprotect(st.TgToken);
  ETgChat.Text := st.TgChat;
  ESmtpHost.Text := st.SmtpHost;
  SSmtpPort.Value := st.SmtpPort;
  CSmtpSec.ItemIndex := EnsureRange(st.SmtpSec, 0, 2);
  ESmtpUser.Text := st.SmtpUser;
  ESmtpPass.Text := Unprotect(st.SmtpPass);
  ESmtpFrom.Text := st.SmtpFrom;
  ESmtpTo.Text := st.SmtpTo;
  EWebhook.Text := st.Webhook;
  XSchedOn.Checked := st.SchedOn;
  ESchedTarget.Text := st.SchedTarget;
  SSchedEvery.Value := st.SchedEvery;
  XTrayClose.Checked := st.TrayClose;
  XMcpScan.Checked := st.McpScan;
  XDeep.Checked := st.DeepIdentify;
  ESnmpComm.Text := st.SnmpCommunity;
  SServePort.Value := st.ServePort;
  LblToken.Caption := IfThen(st.ServeToken <> '', st.ServeToken, '–');
end;

procedure TMainForm.SaveSettingsClick(Sender: TObject);
var
  oldLang: string;
  oldZoom: Integer;
  err: string;
  t: TIpArray;
begin
  if XSchedOn.Checked and not Store.Settings.SchedOn and not ProAllowed(pfSchedule) then
  begin
    XSchedOn.Checked := False;
    ProLockedDlg(pfSchedule);
  end;
  if (Trim(EExtraScope.Text) <> '') and not ParseTargets(EExtraScope.Text, t, err) then
  begin
    MessageDlg(AppName, _('Không hiểu dải / cổng: ') + err, mtWarning, [mbOK], 0);
    Exit;
  end;
  if XAllowPublic.Checked and not Store.Settings.AllowPublic and
    (MessageDlg(AppName, _(ScopeNote) + LineEnding + LineEnding + _('Xác nhận bạn đã được phép quét các địa chỉ công cộng?'),
      mtWarning, [mbYes, mbNo], 0) <> mrYes) then
    XAllowPublic.Checked := False;
  Store.Lock;
  try
    with Store.Settings do
    begin
      oldLang := Lang;
      oldZoom := Zoom;
      case CLang.ItemIndex of
        1: Lang := 'vi';
        2: Lang := 'en';
      else
        Lang := 'auto';
      end;
      if CZoom.ItemIndex >= 0 then
        Zoom := UI_ZOOMS[CZoom.ItemIndex];
      ShowPromo := XPromo.Checked;
      AutoUpdate := XAutoUpd.Checked;
      AutoInstall := XAutoInst.Checked;
      Proxy := Trim(EProxy.Text);
      Threads := SThreads.Value;
      TimeoutMs := STimeout.Value;
      HistoryDays := SHistDays.Value;
      Resolve := XResolve.Checked;
      NetBios := XNetBios.Checked;
      Banners := XBanners.Checked;
      TraceRoutes := XTrace.Checked;
      SaveHistory := XSaveHist.Checked;
      if XAllowPublic.Checked <> AllowPublic then
        AuditLog('scope', 'allowPublic=' + BoolToStr(XAllowPublic.Checked, True));
      AllowPublic := XAllowPublic.Checked;
      ExtraScope := Trim(EExtraScope.Text);
      PortSpec := PortSpecOfCombo;
      AlertOn := XAlertOn.Checked;
      AlertNew := XAlertNew.Checked;
      AlertArp := XAlertArp.Checked;
      AlertPorts := XAlertPorts.Checked;
      AlertGone := XAlertGone.Checked;
      NetRecord := XNetRecord.Checked;
      NetAlertMbps := SNetAlertMbps.Value;
      NetAlertMin := SNetAlertMin.Value;
      NetAlertNew := XNetAlertNew.Checked;
      TgToken := IfThen(Trim(ETgToken.Text) <> '', Protect(Trim(ETgToken.Text)), '');
      TgChat := Trim(ETgChat.Text);
      SmtpHost := Trim(ESmtpHost.Text);
      SmtpPort := SSmtpPort.Value;
      SmtpSec := Max(0, CSmtpSec.ItemIndex);
      SmtpUser := Trim(ESmtpUser.Text);
      SmtpPass := IfThen(ESmtpPass.Text <> '', Protect(ESmtpPass.Text), '');
      SmtpFrom := Trim(ESmtpFrom.Text);
      SmtpTo := Trim(ESmtpTo.Text);
      Webhook := Trim(EWebhook.Text);
      if (XSchedOn.Checked <> SchedOn) or (Trim(ESchedTarget.Text) <> SchedTarget) then
        AuditLog('schedule', BoolToStr(XSchedOn.Checked, True) + ' ' + Trim(ESchedTarget.Text) + ' every=' +
          IntToStr(SSchedEvery.Value));
      SchedOn := XSchedOn.Checked;
      SchedTarget := Trim(ESchedTarget.Text);
      SchedEvery := SSchedEvery.Value;
      TrayClose := XTrayClose.Checked;
      McpScan := XMcpScan.Checked;
      DeepIdentify := XDeep.Checked;
      SnmpCommunity := Trim(ESnmpComm.Text);
      ServePort := SServePort.Value;
    end;
  finally
    Store.Unlock;
  end;
  Store.Save;
  FNextSched := Now + 1 / (24 * 60);
  SetupTray;
  UpdateProxy := Store.Settings.Proxy;
  Promo.Visible := Store.Settings.ShowPromo and Promo.HasApps;
  StatusResize(nil);
  SetStatus(_('Đã lưu cài đặt.'));
  if (oldLang <> Store.Settings.Lang) or (oldZoom <> Store.Settings.Zoom) then
    QueueRelive;   // áp dụng ngay, không mở lại app
end;

procedure TMainForm.AuditClick(Sender: TObject);
begin
  if FileExists(AuditFile) then
    OpenDocument(AuditFile)
  else
    MessageDlg(AppName, _('Chưa có mục nào trong nhật ký.'), mtInformation, [mbOK], 0);
end;

procedure TMainForm.DataDirClick(Sender: TObject);
begin
  OpenDocument(DataDir);
end;

{ ---------- thanh đầu ---------- }

procedure TMainForm.LangClick(Sender: TObject);
var
  p: TPoint;
begin
  case Store.Settings.Lang of
    'vi': LangMenu.Items[0].Checked := True;
    'en': LangMenu.Items[1].Checked := True;
  else
    LangMenu.Items[2].Checked := True;
  end;
  p := BtnLang.ClientToScreen(Point(0, BtnLang.Height));
  LangMenu.PopUp(p.X, p.Y);
end;

procedure TMainForm.LangPick(Sender: TObject);
var
  v: string;
begin
  case (Sender as TMenuItem).Tag of
    0: v := 'vi';
    1: v := 'en';
  else
    v := 'auto';
  end;
  if v = Store.Settings.Lang then
    Exit;
  Store.Lock;
  Store.Settings.Lang := v;
  Store.Unlock;
  Store.Save;
  QueueRelive;   // áp dụng ngay – dựng lại giao diện sau khi menu đóng
end;

procedure TMainForm.ZoomClick(Sender: TObject);
var
  p: TPoint;
begin
  p := BtnZoom.ClientToScreen(Point(0, BtnZoom.Height));
  ZoomMenu.PopUp(p.X, p.Y);
end;

procedure TMainForm.ZoomPick(Sender: TObject);
var
  z: Integer;
begin
  z := (Sender as TMenuItem).Tag;
  (Sender as TMenuItem).Checked := True;
  if z = Store.Settings.Zoom then
    Exit;
  Store.Lock;
  Store.Settings.Zoom := z;
  Store.Unlock;
  Store.Save;
  QueueRelive;
end;

{ cách cũ – chỉ khi không dựng lại ngay được (đang mở hộp thoại modal): hỏi mở lại app }
procedure TMainForm.AskRelaunch;
var
  msg: string;
begin
  msg := _('Đã lưu. Mở lại tNetKit ngay để áp dụng?');
  if FScanner <> nil then
    msg := msg + LineEnding + LineEnding + _('Lần quét đang chạy sẽ dừng.');
  if MessageDlg(AppName, msg, mtConfirmation, [mbYes, mbNo], 0) <> mrYes then
    Exit;
  FRelaunch := True;
  Close;
end;

{ ---------- đổi ngôn ngữ / cỡ chữ áp dụng ngay (dựng lại giao diện, không mở lại app) ----------
  Giao diện dựng bằng mã một lần theo ngôn ngữ (_()) và cỡ chữ (S() / FS()) → đổi thì dựng lại TOÀN BỘ giao diện
  trong CÙNG cửa sổ (giữ vị trí, kích thước, phóng to, khay hệ thống, Application.MainForm):
    1. chụp trạng thái người dùng chọn / gõ (TUiSnap – trang, trang con, ô nhập, ô chọn) + vài thứ riêng (dòng đang
       chọn, khung chi tiết, ô kết quả công cụ);
    2. huỷ mọi component của form trừ Timer / MovedTimer / Tray (+ menu khay) với SvcRebuilding = True – panel nào
       sở hữu dịch vụ nền (bộ nhận nhật ký, máy nhận kiểm kê / lưu lượng / cấu hình, máy chủ đo băng thông, lần đo
       đường truyền / tốc độ, luồng kiểm tra định kỳ, sơ đồ đang mở…) cất vào tnk_services thay vì dừng;
    3. xoá con trỏ cũ trỏ tới component đã huỷ (chỉ quét khối trường giao diện FUiFirst … FUiLast), I18nInit / UiZoom đã đổi,
       BuildUI lại – panel mới nhận lại dịch vụ (SvcTake);
    4. nạp lại dữ liệu từ các trường của form (kết quả quét FDevs / FOffline / FDiff…, lần quét đang chạy FScanner,
       ping FTool, lịch quét FJob, tải bản mới FUpd… vẫn nằm nguyên trong form) rồi khôi phục trạng thái.
  Các việc thoát app (dừng dịch vụ, lưu, cài bản mới, nhả khoá một phiên) ở FormCloseQuery / FormDestroy – không chạy. }

{$IFDEF WINDOWS}
const
  WM_SETREDRAW_ = $000B;   // WM_SETREDRAW (không dùng unit Windows – trùng tên DeleteFile / CopyFile…)
{$ENDIF}

procedure TMainForm.QueueRelive;
begin
  if FReliveQueued then
    Exit;
  FReliveQueued := True;
  // chạy sau khi menu / nút gọi đã xong – huỷ chính menu đang bấm trong lúc xử lý sự kiện của nó là lỗi
  Application.QueueAsyncCall(@ReliveAsync, 0);
end;

{ hộp thoại modal đang mở (Cài đặt nhận nhật ký…, chọn tệp) – không thể huỷ chủ của nó → dùng cách cũ }
function TMainForm.CanRebuild: Boolean;
var
  i: Integer;
begin
  Result := not FRebuilding;
  if not Result then
    Exit;
  for i := 0 to Screen.FormCount - 1 do
    if (Screen.Forms[i] <> Self) and (fsModal in Screen.Forms[i].FormState) then
      Exit(False);
  if Screen.ActiveForm <> nil then
    if (Screen.ActiveForm <> Self) and (fsModal in Screen.ActiveForm.FormState) then
      Exit(False);
end;

procedure TMainForm.ReliveAsync(Data: PtrInt);
var
  t0: QWord;
  phase: Integer;
begin
  FReliveQueued := False;
  if not CanRebuild then
  begin
    AskRelaunch;   // cách cũ: hỏi mở lại
    Exit;
  end;
  t0 := GetTickCount64;
  phase := 0;
  try
    I18nInit(Store.Settings.Lang);
    TranslateLclStrings;
    UiZoom := Store.Settings.Zoom;
    phase := RebuildUI;   // 2 = đã huỷ giao diện cũ
    AuditLog('relive', Format('lang=%s zoom=%d %dms', [CurLang, UiZoom, GetTickCount64 - t0]));  {noi18n}
  except
    on E: Exception do
    begin
      AuditLog('relive-error', E.ClassName + ': ' + E.Message);  {noi18n}
      if phase < 2 then
        phase := 2;   // RebuildUI ném lỗi thì không biết đã huỷ tới đâu – coi như giao diện hỏng
      MessageDlg(AppName, _('Không áp dụng ngay được ngôn ngữ / cỡ chữ mới: ') + E.Message + LineEnding + LineEnding +
        _('tNetKit sẽ mở lại để áp dụng.'), mtWarning, [mbOK], 0);
      FRelaunch := True;
      FQuit := True;
      Close;
    end;
  end;
end;

{ mục menu tạo bằng NewItem (Owner = nil) không nằm trong cây sở hữu – chỉ nằm trong cây Items của menu }
procedure AddMenuItems(L: TFPList; M: TMenuItem);
var
  j: Integer;
begin
  for j := 0 to M.Count - 1 do
  begin
    if L.IndexOf(M.Items[j]) < 0 then
      L.Add(M.Items[j]);
    AddMenuItems(L, M.Items[j]);
  end;
end;

{ huỷ mọi component của form trừ Timer / MovedTimer / khay; xong thì gán nil mọi trường của form còn trỏ vào cái đã huỷ }
procedure TMainForm.DestroyUi;
var
  freed: TFPList;
  keep: TFPList;

  procedure Collect(C: TComponent);
  var
    j: Integer;
  begin
    freed.Add(C);
    for j := 0 to C.ComponentCount - 1 do
      Collect(C.Components[j]);
    if C is TMenu then
      AddMenuItems(freed, TMenu(C).Items);
    if C is TWinControl then
      for j := 0 to TWinControl(C).ControlCount - 1 do
        if freed.IndexOf(TWinControl(C).Controls[j]) < 0 then
          Collect(TWinControl(C).Controls[j]);
  end;

  function Kept(C: TComponent): Boolean;
  begin
    Result := keep.IndexOf(C) >= 0;
  end;

var
  i: Integer;
  p: PPointer;
  c: TComponent;
begin
  freed := TFPList.Create;
  keep := TFPList.Create;
  try
    keep.Add(Timer);
    keep.Add(MovedTimer);
    if Tray <> nil then
    begin
      keep.Add(Tray);
      if Tray.PopUpMenu <> nil then
      begin
        keep.Add(Tray.PopUpMenu);
        for i := 0 to Tray.PopUpMenu.Items.Count - 1 do
          keep.Add(Tray.PopUpMenu.Items[i]);
      end;
    end;
    for i := 0 to ComponentCount - 1 do
      if not Kept(Components[i]) then
        Collect(Components[i]);
    // huỷ từ cuối – component huỷ thì tự rời danh sách của chủ (và có thể kéo theo con), nên tìm lại mỗi lượt
    repeat
      c := nil;
      for i := ComponentCount - 1 downto 0 do
        if not Kept(Components[i]) then
        begin
          c := Components[i];
          Break;
        end;
      if c <> nil then
        c.Free;
    until c = nil;
    // control còn gắn vào form mà không thuộc form (hiếm) cũng huỷ
    for i := ControlCount - 1 downto 0 do
      if not Kept(Controls[i]) then
        Controls[i].Free;
    { xoá con trỏ cũ: trường giao diện (khối FUiFirst…FUiLast – chỉ trường kiểu component) còn trỏ vào component vừa
      huỷ thì gán nil – BuildUI gán lại cái nó tạo; cái tạo có điều kiện thành nil thay vì trỏ vào vùng nhớ đã giải
      phóng. Không quét ngoài khối: trường số / chuỗi / mảng động không bao giờ bị ghi đè }
    p := PPointer(@FUiFirst);
    Inc(p);
    while PtrUInt(p) < PtrUInt(@FUiLast) do
    begin
      if (p^ <> nil) and (freed.IndexOf(p^) >= 0) then
        p^ := nil;
      Inc(p);
    end;
  finally
    keep.Free;
    freed.Free;
  end;
end;

{ kiểm tra khối trường giao diện (chạy thử – TNK_RELIVE_LOG): mọi ô giữa FUiFirst và FUiLast là nil hoặc trỏ tới một
  component còn sống thuộc form (Owner nằm trong cây sở hữu của form) – phát hiện trường không phải component lọt vào
  khối, hoặc con trỏ treo (mục menu tính theo cây Items). Trả về '' nếu ổn, không thì mô tả ô sai đầu tiên }
function TMainForm.CheckUiFields: string;
var
  live: TFPList;
  p: PPointer;
  n: Integer;

  procedure Collect(C: TComponent);
  var
    j: Integer;
  begin
    live.Add(C);
    for j := 0 to C.ComponentCount - 1 do
      Collect(C.Components[j]);
    if C is TMenu then
      AddMenuItems(live, TMenu(C).Items);
  end;

begin
  Result := '';
  if PtrUInt(@FUiLast) <= PtrUInt(@FUiFirst) then
    Exit('FUiLast <= FUiFirst');  {noi18n}
  live := TFPList.Create;
  try
    Collect(Self);
    p := PPointer(@FUiFirst);
    Inc(p);
    n := 0;
    while PtrUInt(p) < PtrUInt(@FUiLast) do
    begin
      if (p^ <> nil) and (live.IndexOf(p^) < 0) then
        Exit(Format('slot %d (offset %d): %p không phải component sống của form', [n,  {noi18n}
          PtrUInt(p) - PtrUInt(Self), p^]));
      Inc(p);
      Inc(n);
    end;
  finally
    live.Free;
  end;
end;

{ dựng lại giao diện theo ngôn ngữ / cỡ chữ hiện tại; trả về 2 khi xong }
function TMainForm.RebuildUI: Integer;
var
  snap: TUiSnap;
  selKey, msg: string;
  devVis, sumVis, wasFav, scanning: Boolean;
  memo: array[0..4] of string;
  ws: TWindowState;
  i, n: Integer;
  it: TListItem;
  d: TDevice;
  b: TTnkButton;
begin
  Result := 0;
  FRebuilding := True;
  Timer.Enabled := False;
  snap := TUiSnap.Create;
  try
    // 1. chụp trạng thái
    snap.Capture(Self);
    ws := WindowState;
    selKey := '';
    d := SelDevice;
    if d <> nil then
      selKey := DevKey(d);
    wasFav := ActiveScanList = LvFav;
    devVis := DevInfo.Visible;
    sumVis := NetSum.Visible;
    memo[0] := MPing.Text;
    memo[1] := MPorts.Text;
    memo[2] := MSubnet.Text;
    memo[3] := MWol.Text;
    memo[4] := MMacLookup.Text;
    scanning := FScanner <> nil;
    Result := 1;

    // 2. huỷ giao diện cũ (dịch vụ của panel → tnk_services)
    DisableAutoSizing;
    {$IFDEF WINDOWS}
    SendMessage(Handle, WM_SETREDRAW_, 0, 0);   // Windows: không vẽ dở dang trong lúc huỷ / dựng (đỡ nháy)
    {$ENDIF}
    try
      Result := 2;
      SvcRebuilding := True;
      try
        DestroyUi;
      finally
        SvcRebuilding := False;
      end;
      FreeAndNil(FNetChoices);   // BuildUI tạo lại

      // 3. dựng lại
      BuildUI;
      LoadSettingsUI;
      RefreshDevices;
      RefreshHistory;
      MonPanel.RefreshList;
      RefreshVerBtn;
      RefreshKitApps;
      SetTrayCaptions;
    finally
      EnableAutoSizing;
      {$IFDEF WINDOWS}
      SendMessage(Handle, WM_SETREDRAW_, 1, 0);
      RedrawWindow(Handle, nil, 0, RDW_ERASE or RDW_FRAME or RDW_INVALIDATE or RDW_ALLCHILDREN);
      {$ENDIF}
    end;
    n := SvcDropAll;   // dịch vụ không có panel nào nhận (không nên có) – dừng đúng cách
    if n > 0 then
      AuditLog('relive', Format('dropped %d', [n]));  {noi18n}

    // 4. nạp lại dữ liệu & khôi phục trạng thái
    snap.Restore(Self);
    LoadLangZoomUI;   // ô Ngôn ngữ / Cỡ chữ ở Cài đặt theo giá trị mới, không theo ô cũ
    MPing.Text := memo[0];
    MPorts.Text := memo[1];
    MSubnet.Text := memo[2];
    MWol.Text := memo[3];
    MMacLookup.Text := memo[4];
    RefreshScanList;
    if wasFav then
      RefreshFavList;
    if Length(FDiff) > 0 then
      LblDiff.Caption := Format(_('%d thay đổi so với lần quét trước (xem thẻ Lịch sử)'), [Length(FDiff)]);
    IpamPanel.Recalc;
    if selKey <> '' then
      for i := 0 to ActiveScanList.Items.Count - 1 do
      begin
        it := ActiveScanList.Items[i];
        if (it.Data <> nil) and (it.ImageIndex >= 0) and (DevKey(TDevice(it.Data)) = selKey) then
        begin
          it.Selected := True;
          it.MakeVisible(False);
          Break;
        end;
      end;
    if devVis then
      DetailsToggle(nil)
    else if sumVis then
    begin
      NetSum.Visible := True;
      SpNetSum.Visible := True;
      SpNetSum.Left := NetSum.Left - SpNetSum.Width;
      NetSum.Refresh;
    end;
    PagesChange(nil);
    if FTool <> nil then   // ping liên tục / quét cổng một máy vẫn chạy
    begin
      if FTool.Kind = tkPing then
        b := BtnPing
      else
        b := BtnPortScan;
      b.Caption := _('Dừng');
      b.Icon := 'square';
      b.Kind := bkWarn;
    end;
    if scanning then
    begin
      BtnScan.Caption := _('Dừng');
      BtnScan.Icon := 'square';
      BtnScan.Kind := bkWarn;
      ScanBarResize(nil);
      Prog.Visible := True;
      StatusResize(nil);
      FLastVer := -1;
      msg := Format(_('Đang quét %s…'), [FScanTarget]);
    end
    else
      msg := _('Đã áp dụng ngôn ngữ và cỡ chữ mới.');
    SetStatus(msg);
    if WindowState <> ws then
      WindowState := ws;
    Application.QueueAsyncCall(@ReliveRepaint, 0);
    Result := 2;
  finally
    snap.Free;
    FRebuilding := False;
    Timer.Enabled := True;
  end;
end;

{ GTK2: ô nhập / ô chữ nhiều dòng tạo trong lúc cửa sổ đang hiện thì khung bo tròn (TFieldFrame) có thể giữ cỡ mặc
  và nằm trên ô – đặt lại sau khi bố cục đã xong }
procedure TMainForm.ReliveRepaint(Data: PtrInt);
begin
  if FRebuilding then
    Exit;
  SyncFieldFrames(Self);
end;

{ chạy thử (chỉ khi đặt biến môi trường): TNK_RELANG=en,vi,en · TNK_REZOOM=125,100 · TNK_RELIVE_EVERY=<ms> (mặc định
  2000) · TNK_RELIVE_LOG=<tệp> ghi mỗi lượt: thời gian dựng, RSS, số dịch vụ cất · TNK_RELIVE_QUIT=<ms> đóng app sau
  lượt cuối (đo rò bộ nhớ bằng bản -gh) }
procedure TMainForm.ReliveTestTick;
var
  ln, lg, zm, rss: string;
  p, k: Integer;
  t0: QWord;
  sl: TStringList;
  f: TextFile;
begin
  if FReliveSteps = nil then
  begin
    lg := EnvUtf8('TNK_RELANG');
    zm := EnvUtf8('TNK_REZOOM');
    FReliveSteps := TStringList.Create;
    if (lg = '') and (zm = '') then
      Exit;
    sl := TStringList.Create;
    try
      sl.CommaText := lg;
      for k := 0 to sl.Count - 1 do
        FReliveSteps.Add(sl[k] + '|');
      sl.CommaText := zm;
      for k := 0 to sl.Count - 1 do
        if k < FReliveSteps.Count then
          FReliveSteps[k] := FReliveSteps[k] + sl[k]
        else
          FReliveSteps.Add('|' + sl[k]);
    finally
      sl.Free;
    end;
    FReliveLog := EnvUtf8('TNK_RELIVE_LOG');
    if FReliveLog <> '' then   // khối trường giao diện sau BuildUI lần đầu
      with TStringList.Create do
        try
          Add('start uifields=' + IfThen(CheckUiFields = '', 'ok', CheckUiFields));  {noi18n}
          SaveToFile(FReliveLog);
        finally
          Free;
        end;
    FReliveAt := GetTickCount64 + QWord(StrToIntDef(EnvUtf8('TNK_RELIVE_EVERY'), 2000)) + 3000;
    Exit;
  end;
  if (FReliveSteps.Count = 0) or (GetTickCount64 < FReliveAt) then
  begin
    if (FReliveSteps.Count = 0) and (FReliveAt > 0) and (EnvUtf8('TNK_RELIVE_QUIT') <> '') and
      (GetTickCount64 > FReliveAt + QWord(StrToIntDef(EnvUtf8('TNK_RELIVE_QUIT'), 3000))) then
    begin
      FReliveAt := 0;
      FQuit := True;
      Close;
    end;
    Exit;
  end;
  ln := FReliveSteps[0];
  FReliveSteps.Delete(0);
  p := Pos('|', ln);
  lg := Copy(ln, 1, p - 1);
  zm := Copy(ln, p + 1, MaxInt);
  if lg <> '' then
    Store.Settings.Lang := lg;
  if zm <> '' then
    Store.Settings.Zoom := StrToIntDef(zm, Store.Settings.Zoom);
  t0 := GetTickCount64;
  ReliveAsync(0);
  rss := '';
  {$IFDEF LINUX}
  sl := TStringList.Create;
  try
    try
      sl.LoadFromFile('/proc/self/status');  {noi18n}
      for k := 0 to sl.Count - 1 do
        if Copy(sl[k], 1, 6) = 'VmRSS:' then  {noi18n}
          rss := Trim(Copy(sl[k], 7, MaxInt));
    except
    end;
  finally
    sl.Free;
  end;
  {$ENDIF}
  if FReliveLog <> '' then
  begin
    AssignFile(f, FReliveLog);
    try
      if FileExists(FReliveLog) then
        Append(f)
      else
        Rewrite(f);
      WriteLn(f, Format('step lang=%s zoom=%d ms=%d rss=%s scanning=%s parked=%d comps=%d uifields=%s',  {noi18n}
        [CurLang, UiZoom, GetTickCount64 - t0, rss, BoolToStr(FScanner <> nil, True), SvcParkedCount, ComponentCount,
        IfThen(CheckUiFields = '', 'ok', CheckUiFields)]));
      CloseFile(f);
    except
    end;
  end;
  FReliveAt := GetTickCount64 + QWord(StrToIntDef(EnvUtf8('TNK_RELIVE_EVERY'), 2000));
end;

procedure TMainForm.HelpClick(Sender: TObject);
begin
  ShowGuide(gkUser);
end;

procedure TMainForm.AboutClick(Sender: TObject);
begin
  ShowAbout(Self, @ManualUpdCheck, @HelpClick);
  RefreshVerBtn;   // Giới thiệu có nút Kiểm tra bản mới
end;

procedure TMainForm.SInstOpenClick(Sender: TObject);
begin
  OpenDocument(ExtractFilePath(ExpandFileName(ParamStr(0))));
end;

{ Di chuyển… chính tNetKit (skill tkit-link mục 6c): chép sang chỗ mới → mở bản ở chỗ mới (--moved-from) → thoát;
  bản mới xoá thư mục cũ & sửa đường dẫn (MovedTick → KitHandleMoved → TnkAfterMove) }
procedure TMainForm.SMoveSelfClick(Sender: TObject);
var
  dst, exe, err, old: string;
  p: TProcess;
begin
  if (FScanner <> nil) or (FJob <> nil) then
  begin
    MessageDlg(AppName, _('Đang quét – dừng quét rồi di chuyển.'), mtInformation, [mbOK], 0);
    Exit;
  end;
  old := ExcludeTrailingPathDelimiter(ExtractFilePath(ExpandFileName(ParamStr(0))));
  dst := KitPickDir('tnk', ExtractFilePath(old) + AppName, Format(_('Di chuyển %s'), [AppName]), False);  {noi18n}
  if dst = '' then
    Exit;
  if KitDirKind('tnk', dst) <> kdEmpty then  {noi18n}
    dst := IncludeTrailingPathDelimiter(dst) + AppName;
  if MessageDlg(Format(_('Di chuyển %s'), [AppName]),
    Format(_('Từ: %s'), [old]) + LineEnding + Format(_('Tới: %s'), [dst]) + LineEnding + LineEnding +
    _('App sẽ chép cả thư mục cài sang chỗ mới, mở lại ở đó rồi xóa chỗ cũ. Hẹn giờ ngủ / dậy, trợ lý AI, khởi động cùng máy, lối tắt được sửa theo.'),
    mtConfirmation, [mbOK, mbCancel], 0) <> mrOK then
    Exit;
  Store.Save;   // cấu hình portable mới nhất đi theo bản chép
  Screen.Cursor := crHourGlass;
  try
    if not KitMoveSelfPrepare('tnk', dst, nil, exe, err) then  {noi18n}
    begin
      Screen.Cursor := crDefault;
      MessageDlg(AppName, Format(_('Không chuyển được %s: %s'), [AppName, err]), mtError, [mbOK], 0);
      Exit;
    end;
  finally
    Screen.Cursor := crDefault;
  end;
  AuditLog('move-self', old + ' -> ' + dst);  {noi18n}
  ReleaseInstanceLock;   // bản ở chỗ mới chờ khoá một phiên (--moved-from như --relaunch)
  p := TProcess.Create(nil);
  try
    p.Executable := exe;
    p.Parameters.Add('--moved-from');  {noi18n}
    p.Parameters.Add(old);
    p.InheritHandles := False;
    p.Options := [];
    try
      p.Execute;
    except
      on E: Exception do
      begin
        MessageDlg(AppName, Format(_('Đã chép sang %s nhưng không mở được app ở đó: %s'), [dst, E.Message]), mtWarning, [mbOK], 0);
        AcquireInstanceLock;
        Exit;
      end;
    end;
  finally
    p.Free;
  end;
  FQuit := True;   // thoát hẳn, không thu xuống khay
  Close;
end;

procedure TMainForm.MovedTick(Sender: TObject);
var
  old: string;
begin
  MovedTimer.Enabled := False;
  Screen.Cursor := crHourGlass;
  try
    old := KitHandleMoved('tnk');  {noi18n}
  finally
    Screen.Cursor := crDefault;
  end;
  if old <> '' then
  begin
    RefreshKitApps;
    MessageDlg(AppName, Format(_('Đã chuyển %s từ %s tới %s.'), [AppName, old, ExcludeTrailingPathDelimiter(ExtractFilePath(ExpandFileName(ParamStr(0))))]) +
      LineEnding + LineEnding + GAfterMoveMsg, mtInformation, [mbOK], 0);
  end;
end;

procedure TMainForm.SettingsClick(Sender: TObject);
begin
  Pages.ActivePage := TsSettings;
end;

procedure TMainForm.ManualUpdCheck(Sender: TObject);
begin
  StartUpdCheck(True);
end;

procedure TMainForm.StartUpdCheck(Manual: Boolean);
begin
  if FUpd <> nil then
    Exit;
  if Manual and (LblUpd <> nil) then
    LblUpd.Caption := _('Đang kiểm tra bản mới…');
  FUpd := TUpdTask.Create(False, Manual, Default(TUpdateInfo));
end;

{ tự kiểm tra: khi mở app (sau ~5 giây), cách lần kiểm tra được trước ≥ 6 giờ – như tFolderAudit }
function TMainForm.AutoUpdDue: Boolean;
begin
  Result := Store.Settings.AutoUpdate and (EnvUtf8('TNK_DATA') = '') and (EnvUtf8('TNK_DEMO') = '') and
    ((Now - Store.Settings.LastUpdCheck >= 6 / 24) or (Store.Settings.LastUpdCheck > Now));
end;

{ chữ khi đang tải bản mới (Đang tải bản mới… x%) – còn lại nút phiên bản tự tính theo tình trạng cập nhật }
procedure TMainForm.SetUpdButton(const Cap: string);
begin
  FDlCap := Cap;
  RefreshVerBtn;
end;

{ nút phiên bản (tGKIT mục 5 – Chuẩn tKit 12/2026, cùng cách tFolderAudit 1.0.25): chữ = phiên bản, màu = tình trạng cập nhật }
procedure TMainForm.RefreshVerBtn;
var
  lv, chk: string;
  st: TUpdState;
begin
  if BtnVer = nil then
    Exit;
  lv := Store.Settings.UpdLatest;
  st := UpdStateOf(lv, Store.Settings.UpdPub);
  if Store.Settings.LastUpdCheck > 0 then
    chk := FormatDateTime('dd/mm/yyyy hh:nn', Store.Settings.LastUpdCheck)
  else
    chk := '–';
  FVerShort := AppVersion;
  if FUpdZip <> '' then
  begin
    BtnVer.Kind := bkWarn;
    BtnVer.Icon := 'rotate-cw';  {noi18n}
    FVerFull := _('Khởi động lại để cập nhật');
    BtnVer.Hint := Format(_('Đã tải bản %s – bấm để khởi động lại và dùng bản mới (đang dùng %s).'), [FUpdInfo.Version, AppVersion]);
  end
  else if (FUpd <> nil) and FUpd.Download then
  begin
    BtnVer.Kind := bkWarn;
    BtnVer.Icon := 'cloud-download';  {noi18n}
    FVerFull := IfThen(FDlCap <> '', FDlCap, Format(_('Đang tải %s…'), [FUpdInfo.Version]));
    BtnVer.Hint := Format(_('Đang tải bản %s ở nền (đang dùng %s).'), [FUpdInfo.Version, AppVersion]);
  end
  else
    case st of
      usLatest:
        begin
          BtnVer.Kind := bkOk;
          BtnVer.Icon := 'check';  {noi18n}
          FVerFull := AppVersion;
          BtnVer.Hint := Format(_('Đang dùng bản mới nhất (%s) · kiểm tra lúc %s – bấm để xem Giới thiệu.'), [AppVersion, chk]);
        end;
      usNew:
        begin
          BtnVer.Kind := bkWarn;
          BtnVer.Icon := 'cloud-download';  {noi18n}
          FVerFull := Format(_('Có bản %s'), [lv]);
          FVerShort := lv;
          BtnVer.Hint := Format(_('Có bản mới %s (đang dùng %s) – bấm để xem có gì mới và cập nhật.'), [lv, AppVersion]);
        end;
      usOld:
        begin
          BtnVer.Kind := bkErr;
          BtnVer.Icon := 'triangle-alert';  {noi18n}
          FVerFull := Format(_('%s · đã cũ'), [AppVersion]);
          BtnVer.Hint := UpdOldReason(lv, Store.Settings.UpdPub) + ' ' + _('Bấm để cập nhật.');
        end;
    else
      begin
        BtnVer.Kind := bkGhost;
        BtnVer.Icon := 'refresh-cw';  {noi18n}
        FVerFull := AppVersion;
        BtnVer.Hint := Format(_('Phiên bản %s · chưa kiểm tra bản mới – bấm để kiểm tra ngay.'), [AppVersion]);
      end;
    end;
  LayoutHeader;
  BtnVer.Invalidate;
end;

procedure TMainForm.BtnVerClick(Sender: TObject);
begin
  if (FUpdZip <> '') or ((FUpd <> nil) and FUpd.Download) then
  begin
    UpdClick(nil);   // đã tải: hỏi khởi động lại · đang tải: chờ
    Exit;
  end;
  case UpdStateOf(Store.Settings.UpdLatest, Store.Settings.UpdPub) of
    usLatest:
      AboutClick(nil);
    usNew, usOld:
      if FUpdInfo.Newer then
        UpdClick(nil)
      else
        StartUpdCheck(True);   // biết có bản mới từ lần trước – hỏi lại để có ghi chú & tệp tải
  else
    StartUpdCheck(True);
  end;
  RefreshVerBtn;
end;

procedure TMainForm.StartUpdDownload(Manual: Boolean);
begin
  if (FUpd <> nil) or (FUpdZip <> '') then
    Exit;
  SetUpdButton(Format(_('Đang tải bản mới… %d%%'), [0]));
  FUpd := TUpdTask.Create(True, Manual, FUpdInfo);
end;

procedure TMainForm.UpdFinished;
var
  u: TUpdTask;
begin
  u := FUpd;
  FUpd := nil;
  try
    if u.Download then
    begin
      if not u.Ok then
      begin
        SetUpdButton(Format(_('Có bản mới %s'), [FUpdInfo.Version]));
        SetStatus(_('Không tải được bản mới: ') + u.Err);
        if u.Manual and (MessageDlg(AppName, _('Không tải được bản mới: ') + u.Err + LineEnding + LineEnding +
          _('Mở trang tải về để tải tay?'), mtWarning, [mbYes, mbNo], 0) = mrYes) then
          OpenURL(IfThen(FUpdInfo.PageUrl <> '', FUpdInfo.PageUrl, ReleasesUrl));
        Exit;
      end;
      FUpdZip := u.Zip;
      FUpdReady := True;   // TimerTick: đợi lúc rảnh rồi đếm ngược khởi động lại
      SetUpdButton(Format(_('Cài bản %s'), [FUpdInfo.Version]));
      SetStatus(Format(_('Đã tải bản mới %s – sẽ khởi động lại để cài khi không quét.'), [FUpdInfo.Version]));
      Exit;
    end;
    if u.Ok then
    begin
      Store.Lock;
      Store.Settings.LastUpdCheck := Now;
      Store.Settings.UpdLatest := u.Info.Version;   // nhớ bản mới nhất & ngày phát hành – nút phiên bản tô màu cả khi chưa có mạng
      Store.Settings.UpdPub := u.Info.Published;
      Store.Unlock;
      Store.Save;
      RefreshVerBtn;
    end;
    if LblUpd <> nil then
      if not u.Ok then
        LblUpd.Caption := _('Không kiểm tra được bản mới: ') + u.Err
      else if u.Info.Newer then
        LblUpd.Caption := Format(_('Có bản mới %s.'), [u.Info.Version])
      else
        LblUpd.Caption := Format(_('Bạn đang dùng bản mới nhất (%s).'), [AppVersion]);
    if not u.Ok then
    begin
      if u.Manual then
        MessageDlg(AppName, _('Không kiểm tra được bản mới: ') + u.Err, mtWarning, [mbOK], 0);
      Exit;
    end;
    if not u.Info.Newer then
    begin
      if u.Manual then
        MessageDlg(AppName, Format(_('Bạn đang dùng bản mới nhất (%s).'), [AppVersion]), mtInformation, [mbOK], 0);
      Exit;
    end;
    if (not u.Manual) and (u.Info.Version = Store.Settings.SkipVersion) then
      Exit;
    FUpdInfo := u.Info;
    SetUpdButton(Format(_('Có bản mới %s'), [u.Info.Version]));
    if u.Manual then
      UpdClick(nil)
    else if Store.Settings.AutoInstall and CanSelfUpdate and (FUpdInfo.AssetUrl <> '') then
      StartUpdDownload(False)   // tự cập nhật: tải ở nền, không hỏi
    else if (Tray <> nil) and Tray.Visible then
    begin
      Tray.BalloonTitle := AppName;
      Tray.BalloonHint := Format(_('Có bản mới tNetKit %s – bấm nút trên thanh đầu để cập nhật.'), [u.Info.Version]);
      Tray.ShowBalloonHint;
    end;
  finally
    u.Free;
  end;
end;

{ TimerTick: phần trăm tải; đã tải xong thì đợi lúc rảnh (không quét, cửa sổ đang hiện, không mở hộp thoại) }
procedure TMainForm.UpdTick;
var
  pct: Int64;
begin
  if (FUpd <> nil) and FUpd.Download and not FUpd.Finished and (FUpdInfo.AssetSize > 0) and (FTick mod 3 = 0) then
  begin
    pct := 100 * FileSizeOf(UpdateStageDir + SafeFileName(FUpdInfo.AssetName)) div FUpdInfo.AssetSize;
    SetUpdButton(Format(_('Đang tải bản mới… %d%%'), [EnsureRange(pct, 0, 100)]));
  end;
  if FUpdReady and (FScanner = nil) and (FJob = nil) and Visible and (WindowState <> wsMinimized) and
    (Screen.ActiveForm = Self) then
  begin
    FUpdReady := False;
    if ShowRestartCountdown(Self, FUpdInfo.Version, 10) then
      RestartToUpdate
    else
    begin
      FApplyZip := FUpdZip;   // cài khi thoát app
      SetStatus(Format(_('Bản %s sẽ được cài khi bạn thoát tNetKit.'), [FUpdInfo.Version]));
    end;
  end;
end;

{ nút quyền quản trị (cách tFolderAudit): app KHÔNG BAO GIỜ tự chạy quyền quản trị – chỉ mở lại khi người dùng bấm }
procedure TMainForm.UpdateAdminButton;
begin
  if IsElevated then
  begin
    BtnAdmin.Kind := bkOk;
    BtnAdmin.Icon := 'shield-check';  {noi18n}
    BtnAdmin.Caption := _('Quyền quản trị');
    BtnAdmin.Hint := _('Đang chạy với quyền quản trị – xem mật khẩu Wi-Fi, đặt IP / DNS, mở cổng tường lửa không phải hỏi UAC từng lần (vẫn hỏi xác nhận).');
    BtnAdmin.Cursor := crDefault;
  end
  else
  begin
    BtnAdmin.Kind := bkWarn;
    BtnAdmin.Icon := 'shield-alert';  {noi18n}
    BtnAdmin.Caption := _('Chạy quyền quản trị');
    BtnAdmin.Hint := _('Mở lại tNetKit với quyền quản trị (qua UAC). Không bấm thì thao tác cần quyền vẫn hỏi UAC từng lần.');
    BtnAdmin.Cursor := crHandPoint;
  end;
  {$IFNDEF WINDOWS}
  BtnAdmin.Visible := IsElevated;   // Linux / macOS: chỉ báo khi đang chạy root
  {$ENDIF}
end;

procedure TMainForm.AdminClick(Sender: TObject);
var
  msg: string;
begin
  if IsElevated then
    Exit;
  msg := _('Mở lại tNetKit với quyền quản trị?');
  if FScanner <> nil then
    msg := msg + LineEnding + LineEnding + _('Lần quét đang chạy sẽ dừng.');
  if MessageDlg(AppName, msg, mtConfirmation, [mbYes, mbNo], 0) <> mrYes then
    Exit;
  if not RelaunchAsAdmin then
  begin
    MessageDlg(AppName, _('Không mở lại được với quyền quản trị (đã huỷ hoặc tài khoản không có quyền).'),
      mtWarning, [mbOK], 0);
    Exit;
  end;
  AuditLog('admin', 'relaunch elevated');  {noi18n}
  FQuit := True;   // không thu xuống khay
  Close;
end;

procedure TMainForm.ToolWatchExpiry(IsDomain: Boolean; const Target: string);
var
  n: Integer;
  note: string;
begin
  n := ExpPanel.AddWatch(Target, '', not IsDomain, IsDomain, note);
  Pages.ActivePage := TsMonitor;
  MonNav.ActivePage := MonNav.PageAt(3);
  if note <> '' then
    MessageDlg(AppName, note, mtInformation, [mbOK], 0);
  if n > 0 then
    SetStatus(Format(_('Đã thêm %d mục vào Hạn dùng – đang đọc ngày hết hạn…'), [n]));
end;

procedure TMainForm.ExpOpenTool(Kind: TExpKind; const Target: string);
begin
  Pages.ActivePage := TsTools;
  if Kind = ekDomain then
    ToolX.OpenWhois(ToolNav, Target)
  else
    ToolX.OpenTls(ToolNav, Target);
end;

procedure TMainForm.RestartToUpdate;
begin
  FApplyZip := FUpdZip;
  FRelaunch := True;
  FQuit := True;   // không thu xuống khay
  Close;
end;

procedure TMainForm.UpdClick(Sender: TObject);
begin
  if FUpd <> nil then
    Exit;
  if FUpdZip <> '' then
  begin
    if ShowRestartCountdown(Self, FUpdInfo.Version, 10) then
      RestartToUpdate;
    Exit;
  end;
  case ShowUpdateDialog(Self, FUpdInfo.Version,
    IfThen(UpdStateOf(Store.Settings.UpdLatest, Store.Settings.UpdPub) = usOld,
      UpdOldReason(Store.Settings.UpdLatest, Store.Settings.UpdPub) + LineEnding + LineEnding, '') + FUpdInfo.Notes,
    CanSelfUpdate and (FUpdInfo.AssetUrl <> '')) of
    ucNow:
      if CanSelfUpdate and (FUpdInfo.AssetUrl <> '') then
        StartUpdDownload(True)
      else
        OpenURL(IfThen(FUpdInfo.PageUrl <> '', FUpdInfo.PageUrl, ReleasesUrl));
    ucSkip:
      begin
        Store.Lock;
        Store.Settings.SkipVersion := FUpdInfo.Version;
        Store.Unlock;
        Store.Save;
        SetUpdButton('');
      end;
  end;
end;

procedure TMainForm.SProActivate(Sender: TObject);
begin
  ShowProActivate(Self);
  LblPro.Caption := ProSettingsText;
  LblPro.Font.Color := ProStateColor;
end;

procedure TMainForm.SBuyClick(Sender: TObject);
begin
  OpenURL(LICENSE_BUY_URL);
end;

procedure TMainForm.SCheckUpdate(Sender: TObject);
begin
  StartUpdCheck(True);
end;

procedure TMainForm.ShowLeftovers;
var
  L: TStringList;
  n: Int64;
begin
  if LblClean = nil then
    Exit;
  L := TStringList.Create;
  try
    n := UpdateLeftovers(L);
    if L.Count = 0 then
      LblClean.Caption := _('Không có bản cũ / file tạm của lần cập nhật trước.')
    else
      LblClean.Caption := Format(_('Bản cũ & file tạm của lần cập nhật trước: %d mục · %s (tự dọn khi mở app).'),
        [L.Count, FmtBytes(n)]);
  finally
    L.Free;
  end;
end;

procedure TMainForm.SCleanUpdates(Sender: TObject);
var
  n: Int64;
begin
  n := CleanUpdateLeftovers;
  ShowLeftovers;
  if n > 0 then
    LblClean.Caption := Format(_('Đã dọn %s.'), [FmtBytes(n)]) + ' ' + LblClean.Caption;
end;

procedure TMainForm.PromoHide(Sender: TObject);
begin
  Promo.Visible := False;
  Store.Settings.ShowPromo := False;
  Store.Save;
  XPromo.Checked := False;
  StatusResize(nil);
end;

procedure TMainForm.PromoShowClick(Sender: TObject);
begin
  Promo.Visible := Promo.HasApps;
  Store.Settings.ShowPromo := True;
  Store.Save;
  XPromo.Checked := True;
  StatusResize(nil);
end;

procedure TMainForm.PagesChange(Sender: TObject);
begin
  TabBar.Sync;
  if Pages.ActivePage = TsDevices then
    RefreshDevices;
  if (Pages.ActivePage = TsHost) and (HostPanel.Host = nil) then
    HostPanel.RefreshHost;
end;

{ thêm dòng vào ô kết quả công cụ; ping liên tục cả ngày không làm ô phình mãi – chỉ giữ ~2000 dòng cuối }
procedure MemoAddCapped(M: TMemo; const Line: string);
const
  MEMO_MAX_LINES = 2000;
  MEMO_TRIM = 500;
var
  i: Integer;
begin
  M.Lines.BeginUpdate;
  try
    M.Lines.Add(Line);
    if M.Lines.Count > MEMO_MAX_LINES then
      for i := 1 to MEMO_TRIM do
        M.Lines.Delete(0);
  finally
    M.Lines.EndUpdate;
  end;
  M.SelStart := Length(M.Text);
end;

{ phiên mới mở khi tNetKit đang chạy (VD extension trình duyệt bấm "Mở trong app", app tKit khác gọi --page) ghi
  open-request.txt rồi thoát → phiên này hiện cửa sổ và chuyển trang }
procedure TMainForm.CheckOpenRequest;
var
  f, pg, forApp: string;
  sl: TStringList;
begin
  f := DataDir + 'open-request.txt';   {noi18n}
  if not FileExists(f) then
    Exit;
  sl := TStringList.Create;
  try
    try
      sl.LoadFromFile(f);
    except
      Exit;   // đang ghi dở – lượt sau đọc lại
    end;
    DeleteFile(f);
    pg := LowerCase(Trim(sl.Values['page']));   {noi18n}
    forApp := LowerCase(Trim(sl.Values['for']));   {noi18n}
  finally
    sl.Free;
  end;
  TrayShow(nil);
  if pg <> '' then
  begin
    AuditLog('kit-page', pg + IfThen(forApp <> '', ' --for ' + forApp));  {noi18n}
    GoPage(pg);
  end;
end;

procedure TMainForm.TimerTick(Sender: TObject);
var
  v: Integer;
  t: string;
begin
  Inc(FTick);
  CheckOpenRequest;
  TabBar.Sync;
  if FScanner <> nil then
  begin
    v := FScanner.Version;
    if FScanner.Total > 0 then
      if FScanner.Tracing then
        Prog.SetData(100, Format('%s · %s %d', [_('Đang dò đường tới Internet & các mạng…'), _('đang bật'),
          FScanner.AliveCount]), 101)
      else
        Prog.SetData(FScanner.DoneCount * 100 / FScanner.Total,
          Format('%d / %d · %s %d', [FScanner.DoneCount, FScanner.Total, _('đang bật'), FScanner.AliveCount]), 101);
    if FScanner.Finished then
      ScanFinished
    // vẽ lại bảng ~1 giây một lần; nhiều thiết bị (> 300 đang bật) thì ~2,4 giây – bảng lớn dựng lại tốn thời gian, đỡ giật
    else if (v <> FLastVer) and (FTick mod IfThen(FScanner.AliveCount > 300, 8, 3) = 0) then
    begin
      FLastVer := v;
      FreeDevices(FDevs);
      FDevs := FScanner.Snapshot;
      RefreshScanList;
    end;
  end;
  if (FRescan <> nil) and FRescan.Finished then
    RescanDone;
  if FTool <> nil then
  begin
    t := FTool.Take;
    if t <> '' then
    begin
      if FTool.Kind = tkPing then
        MemoAddCapped(MPing, t)
      else
        MemoAddCapped(MPorts, t);
    end;
    if FTool.Finished and (t = '') then
      StopTool;
  end;
  if (FUpd <> nil) and FUpd.Finished then
    UpdFinished;
  if (FTick = 16) and AutoUpdDue then
    StartUpdCheck(False);
  UpdTick;
  ToolX.Tick;
  AuditPanel.Tick;
  HostPanel.Tick;
  NetSum.Tick;
  LogPanel.Tick;
  LqPanel.Tick;
  SwPanel.Tick;
  InvPanel.Tick;
  if FTick mod 3 = 0 then
    MonPanel.Tick;
  for v := FSends.Count - 1 downto 0 do
    if TBgTask(FSends[v]).Finished then
    begin
      if TBgTask(FSends[v]).Err <> '' then
        SetStatus(_('Gửi cảnh báo không được: ') + TBgTask(FSends[v]).Err);
      TBgTask(FSends[v]).Free;
      FSends.Delete(v);
    end;
  if FTick mod 10 = 0 then
    SchedTick;
  if (FReliveSteps = nil) or (FReliveSteps.Count > 0) or (FReliveAt > 0) then
    ReliveTestTick;
end;

{ F1: mở Hướng dẫn đúng mục của thẻ đang xem (số mục giống nhau ở bản Việt / Anh) }
procedure TMainForm.FormKey(Sender: TObject; var Key: Word; Shift: TShiftState);
const
  TabSec: array[0..8] of string = ('3', '5', '17', '14', '15', '18', '6', '7', '8');
begin
  if (Key = VK_OEM_COMMA) and (Shift = [ssCtrl]) then
  begin
    Key := 0;
    SettingsClick(nil);
  end
  else if (Key = VK_F1) and (Shift = []) then
  begin
    Key := 0;
    if (Pages.ActivePageIndex = 3) and (MonNav <> nil) and (MonNav.ActivePage = MonNav.PageAt(1)) then
      ShowGuide(gkUser, '19')   { Giám sát › Nhật ký thiết bị }
    else if (Pages.ActivePageIndex = 3) and (MonNav <> nil) and (MonNav.ActivePage = MonNav.PageAt(2)) then
      ShowGuide(gkUser, '22')   { Giám sát › Đường truyền }
    else if (Pages.ActivePageIndex = 1) and (DevNav <> nil) and (DevNav.ActivePage = DevNav.PageAt(1)) then
      ShowGuide(gkUser, '20')   { Kho thiết bị › Máy trạm (agent) }
    else if (Pages.ActivePageIndex = 1) and (DevNav <> nil) and (DevNav.ActivePage = DevNav.PageAt(2)) then
      ShowGuide(gkUser, '23')   { Kho thiết bị › Switch & cổng }
    else if (Pages.ActivePageIndex = 1) and (DevNav <> nil) and (DevNav.ActivePage = DevNav.PageAt(3)) then
      ShowGuide(gkUser, '24')   { Kho thiết bị › Địa chỉ IP }
    else if (Pages.ActivePage = TsHost) and HostPanel.IsWifiPage then
      ShowGuide(gkUser, '25')   { Máy này › Wi-Fi }
    else if (Pages.ActivePage = TsHost) and HostPanel.IsWifiProfPage then
      ShowGuide(gkUser, '27')   { Máy này › Wi-Fi đã lưu }
    else if (Pages.ActivePageIndex = 3) and (MonNav <> nil) and (MonNav.ActivePage = MonNav.PageAt(3)) then
      ShowGuide(gkUser, '28')   { Giám sát › Hạn dùng }
    else if (Pages.ActivePageIndex = 3) and (MonNav <> nil) and (MonNav.ActivePage = MonNav.PageAt(5)) then
      ShowGuide(gkUser, '29')   { Giám sát › Máy in & UPS }
    else if (Pages.ActivePageIndex = 4) and (AudNav <> nil) and (AudNav.ActivePage = AudNav.PageAt(1)) then
      ShowGuide(gkUser, '30')   { Bảo mật › DHCP & AP lạ }
    else if (Pages.ActivePageIndex = 3) and (MonNav <> nil) and (MonNav.ActivePage = MonNav.PageAt(4)) then
      ShowGuide(gkUser, '31')   { Giám sát › Lưu lượng }
    else if (Pages.ActivePageIndex = 6) and (ToolNav.ActivePage = ToolNav.PageAt(11)) then
      ShowGuide(gkUser, '32')   { Công cụ › Đo tốc độ LAN }
    else if (Pages.ActivePageIndex = 6) and (ToolNav.ActivePage = ToolNav.PageAt(13)) then
      ShowGuide(gkUser, '34')   { Công cụ › Email tên miền }
    else if (Pages.ActivePageIndex = 6) and (ToolNav.ActivePage = ToolNav.PageAt(14)) then
      ShowGuide(gkUser, '35')   { Công cụ › Lệch giờ & NTP }
    else if (Pages.ActivePageIndex = 1) and (DevNav <> nil) and (DevNav.ActivePage = DevNav.PageAt(4)) then
      ShowGuide(gkUser, '33')   { Kho thiết bị › Sao lưu cấu hình }
    else if (Pages.ActivePageIndex = 3) and (MonNav <> nil) and (MonNav.ActivePage = MonNav.PageAt(6)) then
      ShowGuide(gkUser, '36')   { Giám sát › Tốc độ Internet }
    else if (Pages.ActivePageIndex = 4) and (AudNav <> nil) and (AudNav.ActivePage = AudNav.PageAt(2)) then
      ShowGuide(gkUser, '37')   { Bảo mật › Lỗ hổng đã công bố }
    else if Pages.ActivePageIndex in [0..8] then
      ShowGuide(gkUser, TabSec[Pages.ActivePageIndex])
    else
      ShowGuide(gkUser);
  end
  else if (Key = VK_F5) and (Shift = []) then
  begin
    Key := 0;
    if FScanner = nil then
      StartScan;
  end
  else if (Key = VK_ESCAPE) and (FScanner <> nil) then
  begin
    Key := 0;
    StopScan;
  end
  else if (Key = VK_F) and (Shift = [ssCtrl]) then
  begin
    Key := 0;
    if Pages.ActivePage = TsDevices then
      EDevFilter.SetFocus
    else
    begin
      Pages.ActivePage := TsScan;
      EFilter.SetFocus;
    end;
  end
  else if (Shift = [ssCtrl]) and (Pages.ActivePage = TsScan) and ((Key = VK_ADD) or (Key = VK_OEM_PLUS)) then
  begin
    Key := 0;
    ExpandAllClick(nil);
  end
  else if (Shift = [ssCtrl]) and (Pages.ActivePage = TsScan) and ((Key = VK_SUBTRACT) or (Key = VK_OEM_MINUS)) then
  begin
    Key := 0;
    CollapseAllClick(nil);
  end
  else if (Key = VK_F2) and (Shift = []) then
  begin
    Key := 0;
    if Pages.ActivePage = TsDevices then
      DevEditClick(nil)
    else
      MRename(nil);
  end;
end;

procedure TMainForm.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
var
  i: Integer;
begin
  if Store.Settings.TrayClose and not FQuit and (Tray <> nil) then
  begin
    // thu nhỏ xuống khay – lịch quét & giám sát chạy tiếp
    CanClose := False;
    Tray.Visible := True;
    Hide;
    Tray.BalloonTitle := AppName;
    Tray.BalloonHint := _('tNetKit vẫn chạy dưới khay (lịch quét, giám sát). Chuột phải biểu tượng › Thoát để đóng hẳn.');
    Tray.ShowBalloonHint;
    Exit;
  end;
  CanClose := True;
  if FJob <> nil then
  begin
    FJob.Cancel;
    FJob.WaitFor;
    FreeDevices(FJob.Res.Devs);
    FreeAndNil(FJob);
  end;
  ToolX.StopAll;
  Monitors.Stop;
  if EnvUtf8('TNK_DEMO') = '' then
    Monitors.Save;
  for i := 0 to FSends.Count - 1 do
    TBgTask(FSends[i]).Free;   // chờ gửi xong (curl tối đa ~30 giây)
  FSends.Clear;
  if FScanner <> nil then
  begin
    FScanner.Cancel;
    FreeAndNil(FScanner);
  end;
  if FRescan <> nil then
  begin
    FRescan.Cancel;
    FreeAndNil(FRescan);
  end;
  StopTool;
  Store.Save;
  Store.SaveInventory;
end;

procedure TMainForm.FormDestroy(Sender: TObject);
var
  err: string;
begin
  if FUpd <> nil then
  begin
    FUpd.WaitFor;
    FreeAndNil(FUpd);
  end;
  FreeDevices(FDevs);
  FreeDevices(FOffline);
  FNewKeys.Free;
  FExpanded.Free;
  FRowAct.Free;
  FreeDevices(FFavDevs);
  FNetChoices.Free;
  FSends.Free;
  // cài bản mới đã tải (khởi động lại để cài; "Để sau" hoặc thoát từ khay → cài khi thoát)
  if (FApplyZip = '') and (FUpdZip <> '') and FileExists(FUpdZip) then
    FApplyZip := FUpdZip;
  if FApplyZip <> '' then
    if not ApplyUpdate(FApplyZip, err) then
    begin
      MessageDlg(AppName, _('Không cài được bản mới: ') + err + LineEnding + LineEnding +
        _('tNetKit sẽ mở lại bản đang dùng. Bạn có thể tải bản mới từ trang phát hành.'), mtWarning, [mbOK], 0);
      OpenURL(ReleasesUrl);
    end;
  FReliveSteps.Free;
  if FRelaunch then
  begin
    ReleaseInstanceLock;
    RelaunchSelf;
  end;
end;

{ ---------- 0.2 → 0.6: giám sát, an toàn, cảnh báo, lịch quét, khay ---------- }

procedure TMainForm.BuildMapTab;
begin
  TsMap := Pages.AddTabSheet;
  TsMap.Caption := _('Sơ đồ mạng');
  MapPanel := TMapPanel.CreatePanel(Self, TsMap);
  MapPanel.GetDevs := @DevsCopy;
  MapPanel.GetRoutes := @RoutesCopy;
  MapPanel.OnStatus := @AuditStatus;
end;

procedure TMainForm.BuildMonitorTab;
var
  pg1, pg2, pg3, pg4: TPanel;
begin
  TsMonitor := Pages.AddTabSheet;
  TsMonitor.Caption := _('Giám sát');
  { 7 trang: Uptime · Nhật ký thiết bị · Đường truyền · Hạn dùng · Lưu lượng · Máy in & UPS · Tốc độ Internet }
  MonNav := TTnkSubNav.CreateNav(Self, TsMonitor, True);
  pg1 := MonNav.AddPage(_('Uptime'), 'activity');
  pg2 := MonNav.AddPage(_('Nhật ký thiết bị'), 'scroll-text');
  MonNav.SetHint(pg1, _('Ping / cổng TCP / trang web theo chu kỳ, báo khi mất kết nối.'));
  MonNav.SetHint(pg2, _('Nhận syslog & SNMP trap từ router, switch, tường lửa, NAS, UPS… – phân loại, gợi ý xử lý, cảnh báo.'));
  pg3 := MonNav.AddPage(_('Đường truyền'), 'gauge');
  MonNav.SetHint(pg3, _('Đo cùng lúc mạng nội bộ · đường truy nhập nhà mạng · Internet: độ trễ, jitter, mất gói – khoanh vùng lỗi nằm ở đâu.'));
  pg4 := MonNav.AddPage(_('Hạn dùng'), 'calendar-clock');
  MonNav.SetHint(pg4, _('Ngày hết hạn chứng chỉ TLS, tên miền, bảo hành, giấy phép, thuê bao – nhắc trước, xuất lịch .ics.'));
  MonPanel := TMonitorPanel.CreatePanel(Self, pg1);
  MonPanel.OnAlerts := @HandleAlerts;
  LogPanel := TDevLogPanel.CreatePanel(Self, pg2);
  LogPanel.OnStatus := @AuditStatus;
  LogPanel.Demo := EnvUtf8('TNK_DEMO') <> '';
  LogPanel.StartIfEnabled;
  LqPanel := TLineQualPanel.CreatePanel(Self, pg3);
  LqPanel.OnStatus := @AuditStatus;
  if EnvUtf8('TNK_DEMO') <> '' then
    LqPanel.LoadDemo;
  ExpPanel := TExpiryPanel.CreatePanel(Self, pg4, EnvUtf8('TNK_DEMO') <> '');
  ExpPanel.OnStatus := @AuditStatus;
  ExpPanel.OnAlerts := @HandleAlerts;
  ExpPanel.GetDevs := @IpamDevs;
  ExpPanel.OnOpenTool := @ExpOpenTool;
  if ToolX <> nil then
    ToolX.OnWatchExpiry := @ToolWatchExpiry;
  pg4 := MonNav.AddPage(_('Lưu lượng'), 'chart-column');
  MonNav.SetHint(pg4, _('Máy nhận NetFlow / IPFIX / sFlow: máy và ứng dụng dùng nhiều băng thông nhất trong mạng.'));
  FlowPanel := TFlowPanel.CreatePanel(Self, pg4, EnvUtf8('TNK_DEMO') <> '');
  FlowPanel.OnStatus := @AuditStatus;
  { Máy in & UPS là theo dõi tình trạng (vật tư, pin, cảnh báo) → thuộc Giám sát (trang 5) }
  pg4 := MonNav.AddPage(_('Máy in & UPS'), 'printer');
  MonNav.SetHint(pg4, _('Tình trạng máy in (mực, trống, kẹt giấy, số trang) và UPS (chạy pin, % pin, phút còn lại) qua SNMP chỉ đọc.'));
  HealthPanel := THealthPanel.CreatePanel(Self, pg4, EnvUtf8('TNK_DEMO') <> '');
  HealthPanel.OnStatus := @AuditStatus;
  HealthPanel.OnAlerts := @HandleAlerts;
  HealthPanel.GetDevs := @IpamDevs;
  { Tốc độ Internet theo lịch + báo cáo gửi nhà mạng (trang 6) }
  pg4 := MonNav.AddPage(_('Tốc độ Internet'), 'arrow-down-up');
  MonNav.SetHint(pg4, _('Đo tải xuống / tải lên / trễ khi có tải theo lịch, so với gói cước – báo cáo % đạt theo khung giờ để gửi nhà mạng.'));
  SpeedPanel := TSpeedPanel.CreatePanel(Self, pg4, EnvUtf8('TNK_DEMO') <> '');
  SpeedPanel.OnStatus := @AuditStatus;
  SpeedPanel.OnAlerts := @HandleAlerts;
end;

procedure TMainForm.LineQualOpen(Sender: TObject);
begin
  Pages.ActivePage := TsMonitor;
  MonNav.ActivePage := MonNav.PageAt(2);
  LqPanel.StartLong;
end;

procedure TMainForm.NetSumToggle(Sender: TObject);
begin
  if NetSum.Visible then
  begin
    NetSumClose(Self);
    Exit;
  end;
  FNetSumHidden := False;
  DevInfo.Visible := False;
  NetSum.Visible := True;
  SpNetSum.Visible := True;
  SpNetSum.Left := NetSum.Left - SpNetSum.Width;
  if (NetSum.Summary = nil) and (FScanner = nil) then
    NetSum.Refresh;
end;

procedure TMainForm.NetSumClose(Sender: TObject);
begin
  if Sender <> nil then
    FNetSumHidden := True;
  NetSum.Visible := False;
  SpNetSum.Visible := DevInfo.Visible;
end;

procedure TMainForm.BuildHostTab;
begin
  TsHost := Pages.AddTabSheet;
  TsHost.Caption := _('Máy này');
  HostPanel := THostPanel.CreatePanel(Self, TsHost);
  HostPanel.OnStatus := @AuditStatus;
  HostPanel.OnAlerts := @HandleAlerts;
  HostPanel.OnRunAdmin := @AdminClick;
  HostPanel.OnLineQuality := @LineQualOpen;
  HostPanel.Demo := EnvUtf8('TNK_DEMO') <> '';
end;

procedure TMainForm.BuildAuditTab;
var
  pg1, pg2: TPanel;
begin
  TsAudit := Pages.AddTabSheet;
  TsAudit.Caption := _('Bảo mật');
  AudNav := TTnkSubNav.CreateNav(Self, TsAudit, True);
  pg1 := AudNav.AddPage(_('Kiểm tra bảo mật'), 'shield-check');
  AudNav.SetHint(pg1, _('Kiểm tra bảo mật chỉ đọc các thiết bị trong lần quét: dịch vụ rủi ro, giao thức cũ, cổng quản trị mở.'));
  pg2 := AudNav.AddPage(_('DHCP & AP lạ'), 'shield-alert');
  AudNav.SetHint(pg2, _('Máy chủ DHCP lạ, điểm phát Wi-Fi lạ / mạng giả phát tên mạng của bạn – kiểm tra thụ động.'));
  RoguePanel := TRoguePanel.CreatePanel(Self, pg2, EnvUtf8('TNK_DEMO') <> '');
  RoguePanel.OnStatus := @AuditStatus;
  RoguePanel.OnAlerts := @HandleAlerts;
  pg2 := AudNav.AddPage(_('Lỗ hổng đã công bố'), 'bug');
  AudNav.SetHint(pg2, _('Đối chiếu hãng / model / firmware thiết bị với CVE (NVD) và danh mục CISA KEV – chỉ dữ liệu công khai, không quét.'));
  CvePanel := TCvePanel.CreatePanel(Self, pg2, EnvUtf8('TNK_DEMO') <> '');
  CvePanel.OnStatus := @AuditStatus;
  CvePanel.OnAlerts := @HandleAlerts;
  AuditPanel := TAuditPanel.CreatePanel(Self, pg1);
  AuditPanel.GetDevs := @DevsCopy;
  AuditPanel.OnStatus := @AuditStatus;
  AuditPanel.OnAlerts := @HandleAlerts;
end;

procedure TMainForm.AuditStatus(const Msg: string);
begin
  SetStatus(Msg);
end;

function TMainForm.RoutesCopy: TScanRoutes;
begin
  if FScanner <> nil then
    Result := nil
  else
    Result := Copy(FRoutes);
end;

function TMainForm.DevsCopy(out Target: string): TDeviceArray;
var
  i, n: Integer;
begin
  Target := FScanTarget;
  Result := nil;
  if FScanner <> nil then
    Exit;
  SetLength(Result, Length(FDevs));
  n := 0;
  for i := 0 to High(FDevs) do
    if FDevs[i].Alive then
    begin
      Result[n] := FDevs[i].Clone;
      Inc(n);
    end;
  SetLength(Result, n);
end;

{ cảnh báo: thanh trạng thái + bóng thông báo ở khay + gửi các kênh (luồng nền, cũng ghi alerts.log) }
procedure TMainForm.HandleAlerts(const A: TAlertArray; const Context: string);
var
  t: TBgTask;
  i, lv: Integer;
  msg: string;
begin
  if Length(A) = 0 then
    Exit;
  lv := 0;
  msg := '';
  for i := 0 to High(A) do
  begin
    lv := Max(lv, A[i].Level);
    if i < 4 then
      msg := msg + A[i].Title + LineEnding;
  end;
  if Length(A) > 4 then
    msg := msg + Format(_('… và %d cảnh báo khác'), [Length(A) - 4]);
  SetStatus(Format(_('%d cảnh báo: %s'), [Length(A), A[0].Title]));
  if Tray <> nil then
  begin
    Tray.Visible := True;
    Tray.BalloonTitle := AppName + ' – ' + LevelName(lv);
    Tray.BalloonHint := Trim(msg);
    if lv >= 2 then
      Tray.BalloonFlags := bfWarning
    else
      Tray.BalloonFlags := bfInfo;
    Tray.ShowBalloonHint;
  end;
  t := TBgTask.Create(tbSend);
  t.Alerts := Copy(A);
  t.A1 := Context;
  t.Start;
  FSends.Add(t);
end;

procedure TMainForm.SetupTray;
var
  m: TPopupMenu;
begin
  if Tray = nil then
  begin
    Tray := TTrayIcon.Create(Self);
    Tray.Icon.Assign(Application.Icon);
    Tray.Hint := AppName;
    Tray.OnClick := @TrayShow;
    Tray.OnDblClick := @TrayShow;
    m := TPopupMenu.Create(Self);
    m.Items.Add(NewItem('', 0, False, True, @TrayShow, 0, ''));
    m.Items.Add(NewItem('', 0, False, True, @TrayQuit, 0, ''));
    Tray.PopUpMenu := m;
  end;
  SetTrayCaptions;
  Tray.Visible := Store.Settings.TrayClose or Store.Settings.SchedOn or (Monitors.Count > 0);
end;

{ chữ menu khay theo ngôn ngữ hiện tại – khay giữ nguyên khi dựng lại cửa sổ (không chớp biểu tượng) }
procedure TMainForm.SetTrayCaptions;
begin
  if (Tray = nil) or (Tray.PopUpMenu = nil) or (Tray.PopUpMenu.Items.Count < 2) then
    Exit;
  Tray.PopUpMenu.Items[0].Caption := _('Mở tNetKit');
  Tray.PopUpMenu.Items[1].Caption := _('Thoát');
  Tray.Hint := AppName;
end;

procedure TMainForm.TrayShow(Sender: TObject);
begin
  Show;
  WindowState := wsNormal;
  BringToFront;
end;

procedure TMainForm.TrayQuit(Sender: TObject);
begin
  FQuit := True;
  Close;
end;

{ quét định kỳ khi app đang mở (TJobThread: quét → lưu → cảnh báo → gửi) }
procedure TMainForm.SchedTick;
var
  j: TScanJob;
  tg: string;
begin
  if FJob <> nil then
  begin
    if not FJob.Finished then
      Exit;
    if FJob.Res.Code = 0 then
    begin
      RefreshDevices;
      RefreshHistory;
      SetStatus(Format(_('Quét định kỳ %s lúc %s: %d thiết bị đang bật, %d cảnh báo.'), [FJobTarget,
        FormatDateTime('hh:nn', Now), Length(FJob.Res.Devs), Length(FJob.Res.Alerts)]));
      if Length(FJob.Res.Alerts) > 0 then
      begin
        Tray.Visible := True;
        Tray.BalloonTitle := AppName + ' – ' + _('Quét định kỳ');
        Tray.BalloonHint := AlertsText(FJob.Res.Alerts, '');
        Tray.ShowBalloonHint;
      end;
      MapPanel.ScanDone(FJob.Res.Devs, FJob.Res.Routes);
    end
    else if FJob.Res.Code > 1 then
      SetStatus(_('Quét định kỳ: ') + FJob.Res.Err);
    FreeDevices(FJob.Res.Devs);
    FreeAndNil(FJob);
  end;
  if not Store.Settings.SchedOn or (FScanner <> nil) or (Now < FNextSched) then
    Exit;
  if not ProAllowed(pfSchedule) then
  begin
    SetStatus(ProLockedMsg(pfSchedule));
    FNextSched := Now + 1;   // nhắc lại sau 1 ngày
    Exit;
  end;
  tg := Trim(Store.Settings.SchedTarget);
  if tg = '' then
    tg := Trim(CTarget.Text);
  if tg = '' then
    Exit;
  FNextSched := Now + Max(5, Store.Settings.SchedEvery) / (24 * 60);
  j := DefaultScanJob(tg);
  j.Source := 'schedule';
  FJobTarget := tg;
  FJob := TJobThread.Create(j);
end;

procedure TMainForm.TestAlertClick(Sender: TObject);
var
  st: TSettings;
  err: string;
  ok: Boolean;
begin
  st := TSettings.Create;
  try
    st.TgToken := Protect(Trim(ETgToken.Text));
    st.TgChat := Trim(ETgChat.Text);
    st.SmtpHost := Trim(ESmtpHost.Text);
    st.SmtpPort := SSmtpPort.Value;
    st.SmtpSec := Max(0, CSmtpSec.ItemIndex);
    st.SmtpUser := Trim(ESmtpUser.Text);
    st.SmtpPass := Protect(ESmtpPass.Text);
    st.SmtpFrom := Trim(ESmtpFrom.Text);
    st.SmtpTo := Trim(ESmtpTo.Text);
    st.Webhook := Trim(EWebhook.Text);
    st.Proxy := Trim(EProxy.Text);
    Screen.Cursor := crHourGlass;
    try
      ok := SendTestAlert((Sender as TComponent).Tag, st, err);
    finally
      Screen.Cursor := crDefault;
    end;
    if not ok and not ProAllowed(pfAlerts) then
      ProLockedDlg(pfAlerts)
    else if ok then
      MessageDlg(AppName, _('Đã gửi thử – kiểm tra tin nhắn / hộp thư.'), mtInformation, [mbOK], 0)
    else
      MessageDlg(AppName, _('Gửi không được: ') + err, mtWarning, [mbOK], 0);
  finally
    st.Free;
  end;
end;

procedure TMainForm.McpCliRefresh;
var
  i: Integer;
  st: TMcpClientState;
begin
  for i := 0 to High(LblMcpCli) do
    if LblMcpCli[i] <> nil then
    begin
      st := McpClientState(i);
      if st.Broken then
      begin
        LblMcpCli[i].Caption := MCP_CLIENTS[i].Name + ' – ' + _('cấu hình lỗi / đặt sai chỗ – bấm Thêm / sửa');
        LblMcpCli[i].Font.Color := ClrDanger;
      end
      else if st.Configured then
      begin
        LblMcpCli[i].Caption := MCP_CLIENTS[i].Name + ' – ' + _('đã thêm');
        LblMcpCli[i].Font.Color := ClrOk;
      end
      else if st.Installed then
      begin
        LblMcpCli[i].Caption := MCP_CLIENTS[i].Name + ' – ' + _('có trên máy, chưa thêm');
        LblMcpCli[i].Font.Color := ClrInk;
      end
      else
      begin
        LblMcpCli[i].Caption := MCP_CLIENTS[i].Name + ' – ' + _('không thấy trên máy');
        LblMcpCli[i].Font.Color := ClrMuted;
      end;
    end;
end;

{ Tag = chỉ số trợ lý AI × 10 + thao tác (0 thêm / sửa · 1 gỡ); 9999 = thêm vào mọi trợ lý AI có trên máy }
procedure TMainForm.McpCliClick(Sender: TObject);
var
  k, a, i: Integer;
  msg, all: string;
  ok, done: Boolean;
begin
  k := TComponent(Sender).Tag;
  all := '';
  done := False;
  Screen.Cursor := crHourGlass;
  try
    if k = 9999 then
    begin
      for i := 0 to High(MCP_CLIENTS) do
        if McpClientState(i).Installed then
        begin
          ok := McpClientInstall(i, McpCliExe, [], msg);
          all := all + IfThen(ok, '✓ ', '✗ ') + MCP_CLIENTS[i].Name + LineEnding + IfThen(msg <> '', msg + LineEnding);
          done := True;
        end;
      if not done then
        all := _('Không thấy trợ lý AI nào trên máy này – cài Claude Desktop (claude.ai/download) hoặc chọn từng dòng ở dưới để tạo cấu hình.');
    end
    else
    begin
      a := k mod 10;
      k := k div 10;
      if (k < 0) or (k > High(MCP_CLIENTS)) then
        Exit;
      if a = 1 then
        ok := McpClientUninstall(k, msg)
      else
        ok := McpClientInstall(k, McpCliExe, [], msg);
      all := IfThen(ok, IfThen(a = 1, _('Đã gỡ khỏi '), _('Đã thêm vào ')), _('Lỗi – ')) + MCP_CLIENTS[k].Name + LineEnding + msg;
      done := ok and (a = 0);
    end;
  finally
    Screen.Cursor := crDefault;
  end;
  AuditLog('mcp-clients', IfThen(TComponent(Sender).Tag = 9999, 'all', IntToStr(TComponent(Sender).Tag)));  {noi18n}
  McpCliRefresh;
  if done then
    all := all + LineEnding + _('Bước cuối: thoát hẳn trợ lý AI (Claude Desktop: chuột phải biểu tượng ở khay hệ thống › Quit) rồi mở lại.') +
      ' ' + _('Trong chat mới hỏi: "Dùng tnetkit liệt kê thiết bị lạ trong mạng."');
  MessageDlg(AppName, all, mtInformation, [mbOK], 0);
end;

procedure TMainForm.CopyMcpClick(Sender: TObject);
begin
  Clipboard.AsText := MMcpCfg.Text;
  SetStatus(_('Đã sao chép cấu hình MCP.'));
end;

procedure TMainForm.NewTokenClick(Sender: TObject);
begin
  Store.Lock;
  Store.Settings.ServeToken := '';
  Store.Unlock;
  LblToken.Caption := ServeToken;   // tạo & lưu mã mới
  AuditLog('serve-token', 'new');
end;

procedure TMainForm.MTls(Sender: TObject);
var
  d: TDevice;
  p: Word;
begin
  d := SelDevice;
  if d = nil then
    Exit;
  p := 443;
  if not d.HasPort(443) then
    if d.HasPort(8443) then
      p := 8443
    else if d.HasPort(3389) then
      p := 3389;
  Pages.ActivePage := TsTools;
  ToolX.OpenTls(ToolNav, d.IpText + ':' + IntToStr(p));
end;

procedure TMainForm.MTrace(Sender: TObject);
var
  d: TDevice;
begin
  d := SelDevice;
  if d = nil then
    Exit;
  Pages.ActivePage := TsTools;
  ToolX.OpenTrace(ToolNav, d.IpText);
end;

procedure TMainForm.MMonitor(Sender: TObject);
var
  d: TDevice;
  k: TKnown;
begin
  d := SelDevice;
  if d = nil then
    Exit;
  k := Store.FindKnown(DevKey(d));
  MonPanel.AddTarget(d.IpText, IfThen(UserName(d) <> '', UserName(d), d.DisplayName));
  Pages.ActivePage := TsMonitor;
  MonNav.ActivePage := MonNav.PageAt(0);
  DevNav.ActivePage := DevNav.PageAt(0);
  SetupTray;
end;

{ ---------- dữ liệu mẫu (ảnh chụp giao diện / thử nghiệm: TNK_DEMO=1) ---------- }

procedure TMainForm.LoadDemo;
type
  TDemo = record
    Ip, Mac, Host, Nb, Ports: string;
    Kind: TDevKind;
    Rtt, Ttl: Integer;
  end;
const
  D: array[0..16] of TDemo = (
    (Ip: '192.168.1.1'; Mac: 'E4:8D:8C:12:34:01'; Host: 'router.lan'; Nb: ''; Ports: '22,53,80,443,8291'; Kind: dkRouter; Rtt: 1; Ttl: 64),
    (Ip: '192.168.1.2'; Mac: '00:11:32:AB:CD:02'; Host: 'nas01.lan'; Nb: 'NAS01'; Ports: '22,139,445,5000,5001'; Kind: dkNas; Rtt: 1; Ttl: 64),
    (Ip: '192.168.1.5'; Mac: '00:15:5D:01:02:05'; Host: 'dc01.congty.local'; Nb: 'DC01'; Ports: '53,88,135,389,445,3389'; Kind: dkServer; Rtt: 1; Ttl: 128),
    (Ip: '192.168.1.10'; Mac: '00:50:56:9A:10:10'; Host: 'erp.congty.local'; Nb: 'ERP01'; Ports: '80,135,443,445,1433,3389'; Kind: dkServer; Rtt: 1; Ttl: 128),
    (Ip: '192.168.1.20'; Mac: '30:05:5C:45:67:20'; Host: ''; Nb: ''; Ports: '80,443,515,631,9100'; Kind: dkPrinter; Rtt: 3; Ttl: 64),
    (Ip: '192.168.1.31'; Mac: 'BC:AD:28:11:22:31'; Host: ''; Nb: ''; Ports: '80,554,8000'; Kind: dkCamera; Rtt: 2; Ttl: 64),
    (Ip: '192.168.1.32'; Mac: '3C:EF:8C:11:22:32'; Host: ''; Nb: ''; Ports: '23,80,554,37777'; Kind: dkCamera; Rtt: 2; Ttl: 64),
    (Ip: '192.168.1.50'; Mac: 'D8:BB:C1:AA:00:50'; Host: 'ketoan-01.congty.local'; Nb: 'KETOAN-01'; Ports: '135,139,445'; Kind: dkPc; Rtt: 1; Ttl: 128),
    (Ip: '192.168.1.51'; Mac: '8C:EC:4B:AA:00:51'; Host: 'kinhdoanh-02.congty.local'; Nb: 'KINHDOANH-02'; Ports: '135,139,445,3389'; Kind: dkPc; Rtt: 1; Ttl: 128),
    (Ip: '192.168.1.52'; Mac: 'F8:75:A4:AA:00:52'; Host: ''; Nb: 'GIAMDOC'; Ports: '135,139,445'; Kind: dkPc; Rtt: 2; Ttl: 128),
    (Ip: '192.168.1.60'; Mac: 'B8:27:EB:00:00:60'; Host: 'pi-hole.lan'; Nb: ''; Ports: '22,53,80'; Kind: dkServer; Rtt: 1; Ttl: 64),
    (Ip: '192.168.1.77'; Mac: 'DA:A1:19:3C:44:77'; Host: ''; Nb: ''; Ports: ''; Kind: dkPhone; Rtt: 38; Ttl: 64),
    (Ip: '192.168.1.88'; Mac: '24:0A:C4:12:00:88'; Host: ''; Nb: ''; Ports: '80'; Kind: dkIot; Rtt: 12; Ttl: 255),
    (Ip: '192.168.1.120'; Mac: '00:1A:11:5E:01:20'; Host: ''; Nb: ''; Ports: '21,22,23,80'; Kind: dkUnknown; Rtt: 4; Ttl: 64),
    (Ip: '10.20.0.1'; Mac: '00:1D:AA:20:00:01'; Host: ''; Nb: ''; Ports: '53,443'; Kind: dkRouter; Rtt: 28; Ttl: 254),
    (Ip: '10.20.0.15'; Mac: 'D8:BB:C1:AA:20:15'; Host: ''; Nb: 'CN-KETOAN'; Ports: '135,139,445'; Kind: dkPc; Rtt: 29; Ttl: 126),
    (Ip: '10.20.0.30'; Mac: '30:05:5C:45:20:30'; Host: ''; Nb: ''; Ports: '80,9100'; Kind: dkPrinter; Rtt: 31; Ttl: 62)
  );
var
  off: TDeviceArray;
  i, j: Integer;
  dv: TDevice;
  ip: TIPv4;
  p: TStringArray;
  mt: TMonTarget;
begin
  FreeDevices(FDevs);
  SetLength(FDevs, Length(D));
  for i := 0 to High(D) do
  begin
    dv := TDevice.Create;
    StrToIp(D[i].Ip, ip);
    dv.Ip := ip;
    dv.Alive := True;
    dv.Done := True;
    dv.Method := 'ICMP';
    dv.Mac := D[i].Mac;
    dv.Vendor := VendorOf(D[i].Mac);
    dv.HostName := D[i].Host;
    dv.NbName := D[i].Nb;
    dv.Kind := D[i].Kind;
    dv.RttMs := D[i].Rtt;
    dv.Ttl := D[i].Ttl;
    dv.IsGateway := i = 0;
    dv.IsDns := i = 0;
    if D[i].Nb <> '' then
      dv.NbGroup := 'CONGTY';  {noi18n}
    case i of
      1: dv.Shares := ['Backup', 'Media', 'Public'];  {noi18n}
      2: dv.Shares := ['NETLOGON', 'SYSVOL', 'PhongBan'];  {noi18n}
      7: dv.NbUser := 'ketoan';  {noi18n}
      9: dv.Shares := ['Scan'];  {noi18n}
    end;
    dv.PortsScanned := True;
    p := D[i].Ports.Split([','], TStringSplitOptions.ExcludeEmpty);
    SetLength(dv.Ports, Length(p));
    for j := 0 to High(p) do
      dv.Ports[j].Port := StrToInt(p[j]);
    FDevs[i] := dv;
  end;
  FScanTarget := '192.168.1.0/24, 10.20.0.0/24';  {noi18n}
  FRoutes := DemoRoutes;
  FScanWhen := Now;
  CTarget.Text := FScanTarget;
  if Store.KnownCount = 0 then
  begin
    Store.SetUserInfo('E4:8D:8C:12:34:01', _('Router tầng 1'), '', _('Hạ tầng'), True);
    Store.SetUserInfo('00:11:32:AB:CD:02', _('NAS lưu trữ'), _('Sao lưu hằng đêm 23:00'), _('Hạ tầng'), True);
    Store.SetUserInfo('30:05:5C:45:67:20', _('Máy in phòng kế toán'), '', _('Văn phòng'), True);
    Store.SetUserInfo('BC:AD:28:11:22:31', _('Camera cổng chính'), '', _('Camera'), True);
    Store.MergeScan(FDevs, Now - 1);
    Store.DeleteKnown('00:1A:11:5E:01:20');
    Store.DeleteKnown('DA:A1:19:3C:44:77');
    Store.SetFav('E4:8D:8C:12:34:01', '192.168.1.1', '', '', '', True);  {noi18n}
    Store.SetFav('00:11:32:AB:CD:02', '192.168.1.2', '', '', '', True);  {noi18n}
    Store.SetFav('00:15:5D:01:02:05', '192.168.1.5', '', '', '', True);  {noi18n}
    // 3 thiết bị đã thấy hôm trước, lần này không trả lời → Offline (chế độ quét cập nhật)
    SetLength(off, 3);
    for i := 0 to 2 do
    begin
      off[i] := TDevice.Create;
      off[i].Alive := True;
      off[i].Done := True;
    end;
    StrToIp('192.168.1.45', off[0].Ip);  {noi18n}
    off[0].Mac := 'F0:2F:74:3A:10:45';  {noi18n}
    off[0].HostName := 'LAPTOP-SALES02';  {noi18n}
    off[0].Kind := dkPc;
    StrToIp('192.168.1.62', off[1].Ip);  {noi18n}
    off[1].Mac := '7A:21:9C:5D:0E:62';  {noi18n}
    off[1].Kind := dkPhone;
    StrToIp('10.20.0.31', off[2].Ip);  {noi18n}
    off[2].Mac := '30:05:5C:45:20:31';  {noi18n}
    off[2].Kind := dkPrinter;
    for i := 0 to 2 do
      off[i].Vendor := VendorOf(off[i].Mac);
    Store.MergeScan(off, Now - 2.3);
    FreeDevices(off);
  end;
  FLive := True;
  FOffSure := True;
  RebuildOffline;
  FNewKeys.Clear;
  FNewKeys.Add('00:1A:11:5E:01:20');
  FNewKeys.Add('DA:A1:19:3C:44:77');
  RefreshScanList;
  RefreshDevices;
  NetSum.Visible := True;
  SpNetSum.Visible := True;
  NetSum.Refresh;
  // 2 thiết bị mới (khớp FNewKeys) – để báo cáo / xuất báo cáo có mục Thay đổi
  SetLength(FDiff, 0);
  for i := 0 to High(FDevs) do
    if FNewKeys.IndexOf(FDevs[i].Mac) >= 0 then
    begin
      SetLength(FDiff, Length(FDiff) + 1);
      FDiff[High(FDiff)].Kind := dfNew;
      FDiff[High(FDiff)].Key := FDevs[i].Mac;
      FDiff[High(FDiff)].Ip := FDevs[i].IpText;
      FDiff[High(FDiff)].Name := FDevs[i].DisplayName;
      FDiff[High(FDiff)].Detail := FDevs[i].Vendor;
    end;
  LblDiff.Caption := Format(_('%d thay đổi so với lần quét trước (xem thẻ Lịch sử)'), [Length(FDiff)]);
  // giám sát & an toàn mẫu (không lưu, không chạy luồng kiểm tra)
  if Monitors.Count = 0 then
    for i := 0 to 4 do
    begin
      mt := TMonTarget.Create;
      case i of
        0: begin mt.Name := _('Router tầng 1'); mt.Host := '192.168.1.1'; mt.Kind := mkPing; end;  {noi18n}
        1: begin mt.Name := 'ERP – Remote Desktop'; mt.Host := '192.168.1.10'; mt.Kind := mkTcp; mt.Port := 3389; end;  {noi18n}
        2: begin mt.Name := _('NAS lưu trữ'); mt.Host := '192.168.1.2'; mt.Kind := mkHttp; mt.Url := 'https://192.168.1.2:5001'; end;  {noi18n}
        3: begin mt.Name := _('Camera cổng chính'); mt.Host := '192.168.1.31'; mt.Kind := mkTcp; mt.Port := 554; end;  {noi18n}
        4: begin mt.Name := 'Website'; mt.Host := 'www.example.com'; mt.Kind := mkHttp; mt.Url := 'https://www.example.com'; end;  {noi18n}
      end;
      mt.Interval := 60;
      mt.Enabled := True;
      for j := 1 to 60 do
        mt.AddSample(IfThen((i = 3) and (j > 52), -1, 1 + Random(4) + i * 6));
      mt.Checks := 1440;
      mt.UpChecks := IfThen(i = 3, 1402, 1440 - i);
      mt.State := TMonState(IfThen(i = 3, Ord(msDown), Ord(msUp)));
      mt.LastMs := IfThen(i = 3, -1, 2 + i * 6);
      mt.LastErr := IfThen(i = 3, _('Cổng không mở'), '');
      mt.LastCheck := Now;
      Monitors.Add(mt);
    end;
  MonPanel.RefreshList;
  SetLength(AuditPanel.Findings, 5);
  for i := 0 to 4 do
    with AuditPanel.Findings[i] do
    begin
      Verified := i <> 3;
      case i of
        0: begin Ip := '192.168.1.32'; Port := 23; Severity := svHigh; Title := _('Telnet đang mở'); Fix := _('Tắt Telnet, dùng SSH.'); end;  {noi18n}
        1: begin Ip := '192.168.1.120'; Port := 21; Severity := svHigh; Title := _('FTP không mã hóa'); Fix := _('Dùng SFTP / FTPS.'); end;  {noi18n}
        2: begin Ip := '192.168.1.10'; Port := 3389; Severity := svMedium; Title := _('Chứng chỉ tự ký'); Fix := _('Cài chứng chỉ do CA nội bộ cấp.'); end;  {noi18n}
        3: begin Ip := '192.168.1.60'; Port := 22; Severity := svLow; Title := _('Phiên bản SSH cũ'); Fix := _('Cập nhật OpenSSH.'); end;  {noi18n}
        4: begin Ip := '192.168.1.1'; Port := 1900; Severity := svLow; Title := _('UPnP bật trên router'); Fix := _('Tắt UPnP nếu không cần.'); end;  {noi18n}
      end;
      Detail := Title;
    end;
  AuditPanel.Fill;
  DemoMap;
  SetStatus(Format(_('Xong · %d thiết bị đang bật · %d offline · %d lần đầu thấy · %s'), [Length(FDevs), Length(FOffline), 2,
    FormatDateTime('hh:nn:ss', Now)]));
end;

{ KitOnMoved của tNetKit: sửa phần riêng của app sau khi thư mục cài đổi chỗ – hẹn giờ ngủ / dậy (Task Scheduler gọi
  tNetKit-cli ở chỗ cũ), trợ lý AI (MCP) đã thêm, khởi động cùng máy }
procedure TnkAfterMove(const OldDir, NewDir: string);
var
  plans: TPowerPlanArray;
  i, np, nm, bad: Integer;
  msg, err: string;
begin
  np := 0;
  nm := 0;
  bad := 0;
  plans := LoadPlans;
  for i := 0 to High(plans) do
    if plans[i].Enabled then
      if ApplyPlan(plans[i], err) then
        Inc(np)
      else
        Inc(bad);
  for i := 0 to High(MCP_CLIENTS) do
    if McpClientState(i).Configured and McpClientInstall(i, McpCliExe, [], msg) then
      Inc(nm);
  if StartupEnabled then
    SetStartup(True, err);
  KitBrowserRefresh('tnk', McpCliExe);   // extension trình duyệt: ghi lại đường dẫn bản dòng lệnh mới   {noi18n}
  GAfterMoveMsg := Format(_('Đã sửa: %d hẹn giờ ngủ / dậy, %d trợ lý AI, khởi động cùng máy, lối tắt Desktop / Start menu.'), [np, nm]);
  if bad > 0 then
    GAfterMoveMsg := GAfterMoveMsg + LineEnding + Format(_('%d hẹn giờ chưa sửa được – mở Máy này › Nguồn & đánh thức, tắt rồi bật lại.'), [bad]);
end;

procedure TMainForm.RefreshBrowser;
begin
  if FBrowserLbl <> nil then
    FBrowserLbl.Caption := KitBrowserSummary('tnk');   {noi18n}
end;

procedure TMainForm.BrowserConnectClick(Sender: TObject);
var
  msg: string;
  n: Integer;
begin
  n := KitBrowserInstallAll('tnk', McpCliExe, msg);   {noi18n}
  RefreshBrowser;
  if n > 0 then
    MessageDlg(AppName, Format(_('Đã kết nối %d trình duyệt. Cài extension tKit tinsoftware rồi bấm Làm mới trong extension.'), [n]) +
      LineEnding + LineEnding + Trim(msg), mtInformation, [mbOK], 0)
  else
    MessageDlg(AppName, Trim(msg), mtWarning, [mbOK], 0);
end;

procedure TMainForm.BrowserRemoveClick(Sender: TObject);
var
  b: TKitBrowser;
  m, all: string;
begin
  all := '';
  for b := Low(TKitBrowser) to High(TKitBrowser) do
    if KitBrowserState('tnk', b).Registered then   {noi18n}
    begin
      KitBrowserUninstall('tnk', b, m);   {noi18n}
      all := all + m + LineEnding;
    end;
  RefreshBrowser;
  MessageDlg(AppName, IfThen(all <> '', Trim(all), _('Chưa kết nối trình duyệt nào.')), mtInformation, [mbOK], 0);
end;

{ chụp ảnh / kiểm thử: TNK_TAB=0..8 (thẻ), TNK_TOOL=0..11 (trang Công cụ), TNK_REF=<mục> (Tra cứu), TNK_MAC=<chữ> (tự tra MAC), TNK_HOSTPAGE=0..5 (thẻ Máy này), TNK_MONPAGE=0..1 (thẻ Giám sát), TNK_DEVPAGE=0..1 (thẻ Kho thiết bị), TNK_SETPAGE=0..5,
  TNK_DLG=about|edit|update|restart|export|newmap|hostip|logcfg (update / restart: hộp Có bản mới / đếm ngược khởi động lại với bản giả 9.9.9;
  export: hộp Xuất báo cáo, TNK_EXPORT=0..5 định dạng, 5 = Hồ sơ mạng bàn giao) }
procedure TMainForm.RefreshKitApps;
var
  i: Integer;
begin
  for i := 0 to High(FKitLbl) do
    if FKitLbl[i] <> nil then
    begin
      FKitLbl[i].Caption := KitStatusText(KIT_APPS[i].Key);
      // Di chuyển… chỉ hiện khi app đã có; ẩn thì Giới thiệu dời vào chỗ đó (skill tkit-link mục 6c)
      if (FKitMove[i] <> nil) and (FKitAbout[i] <> nil) then
      begin
        FKitMove[i].Visible := KitInstalledDir(KIT_APPS[i].Key) <> '';
        if FKitMove[i].Visible then
          FKitAbout[i].Left := FKitMove[i].Left + FKitMove[i].Width + S(10)
        else
          FKitAbout[i].Left := FKitMove[i].Left;
      end;
    end;
  if LblInstDir <> nil then
    LblInstDir.Caption := ExcludeTrailingPathDelimiter(ExtractFilePath(ExpandFileName(ParamStr(0)))) + '  ·  ' +
      IfThen(IsPortable, _('bản portable – cấu hình & dữ liệu nằm trong thư mục này, đi theo khi di chuyển'),
        Format(_('cấu hình & dữ liệu ở %s (không di chuyển)'), [ExcludeTrailingPathDelimiter(DataDir)]));
end;

procedure TMainForm.KitActClick(Sender: TObject);
var
  k, a: Integer;
  f: TKitFound;
begin
  // Tag = chỉ số app × 10 + thao tác (skill tkit-link mục 6a: Mở · Cài / cài lại… · Chọn đường dẫn… · Giới thiệu)
  k := TComponent(Sender).Tag div 10;
  a := TComponent(Sender).Tag mod 10;
  if (k < 0) or (k > High(KIT_APPS)) then
    Exit;
  case TKitAction(a) of
    kaOpen: KitOpenApp(KIT_APPS[k].Key, [], '');
    kaInstall:
      if KitInstallDialog(KIT_APPS[k].Key, '', f) then
        AuditLog('kit-install', KIT_APPS[k].Name + ' ' + f.Path);  {noi18n}
    kaChoose: KitChooseExe(KIT_APPS[k].Key, f);
    kaMove:
      if KitMoveDialog(KIT_APPS[k].Key) then
        AuditLog('kit-move', KIT_APPS[k].Name + ' ' + KitInstalledDir(KIT_APPS[k].Key));  {noi18n}
    kaAbout: OpenURL(KIT_APPS[k].Page);
  end;
  RefreshKitApps;
end;

{ link trong Tra cứu: 'tool:<công cụ>' (trang trong Công cụ) · 'page:<thẻ>' (như --page) }
procedure TMainForm.RefApp(const Target: string);
const
  TOOLS: array[0..14] of string = ('ping', 'ports', 'subnet', 'wol', 'mac', 'trace', 'dns', 'tls', 'http', 'whois',
    'discover', 'bw', 'ref', 'mail', 'ntp');   {noi18n}
var
  i: Integer;
begin
  if StartsText('page:', Target) then   {noi18n}
  begin
    GoPage(LowerCase(Copy(Target, 6, MaxInt)));
    Exit;
  end;
  for i := 0 to High(TOOLS) do
    if SameText('tool:' + TOOLS[i], Target) then   {noi18n}
    begin
      Pages.ActivePage := TsTools;
      ToolNav.ActivePage := ToolNav.PageAt(i);
      Exit;
    end;
end;

procedure TMainForm.OpenPageArg;
var
  i: Integer;
  pg, forApp: string;
begin
  pg := '';
  forApp := '';
  for i := 1 to ParamCount - 1 do
    if SameText(ParamStr(i), '--page') then   {noi18n}
      pg := LowerCase(ParamStr(i + 1))
    else if SameText(ParamStr(i), '--for') then   {noi18n}
      forApp := LowerCase(ParamStr(i + 1));
  if pg = '' then
    Exit;
  AuditLog('kit-page', pg + IfThen(forApp <> '', ' --for ' + forApp));  {noi18n}
  GoPage(pg);
end;

{ mở thẻ / trang theo tên – dùng chung cho --page (app khác gọi sang) và link 'page:' trong Công cụ › Tra cứu }
procedure TMainForm.GoPage(const pg: string);
var
  t: string;
  hist: THistArray;
  w: TDateTime;
begin
  case pg of
    'scan', 'shares':   {noi18n}
      begin
        Pages.ActivePage := TsScan;
        ScanNav.ActivePage := PgScanRes;
        { chưa có kết quả trong phiên: mở lần quét gần nhất }
        if (Length(FDevs) = 0) and (FScanner = nil) then
        begin
          hist := ListHistory;
          if Length(hist) > 0 then
          begin
            FDevs := LoadScan(hist[0].FileName, t, w);
            FRoutes := LoadScanRoutes(hist[0].FileName);
            FScanTarget := t;
            FScanWhen := w;
            FLive := False;
            FOffSure := True;
            RebuildOffline;
            RefreshScanList;
          end;
        end;
        if pg = 'shares' then   {noi18n}
        begin
          ExpandAllClick(nil);
          SetStatus(_('Thư mục chia sẻ hiện dưới từng máy – chuột phải vào một chia sẻ › Mở bằng tFolderAudit. Chưa có thì quét mạng (bật NetBIOS).'));
        end;
      end;
    'inventory': begin Pages.ActivePage := TsDevices; DevNav.ActivePage := DevNav.PageAt(0); end;   {noi18n}
    'endpoints': begin Pages.ActivePage := TsDevices; DevNav.ActivePage := DevNav.PageAt(1); end;   {noi18n}
    'switches': begin Pages.ActivePage := TsDevices; DevNav.ActivePage := DevNav.PageAt(2); end;   {noi18n}
    'ip-plan': begin Pages.ActivePage := TsDevices; DevNav.ActivePage := DevNav.PageAt(3); end;   {noi18n}
    'map': Pages.ActivePage := TsMap;   {noi18n}
    'monitor': begin Pages.ActivePage := TsMonitor; MonNav.ActivePage := MonNav.PageAt(0); end;   {noi18n}
    'logs': begin Pages.ActivePage := TsMonitor; MonNav.ActivePage := MonNav.PageAt(1); end;   {noi18n}
    'line-quality': begin Pages.ActivePage := TsMonitor; MonNav.ActivePage := MonNav.PageAt(2); end;   {noi18n}
    'security': Pages.ActivePage := TsAudit;   {noi18n}
    'host', 'host-shares', 'host-nics', 'wifi', 'net-apps', 'connections', 'listening', 'net-usage', 'power':   {noi18n}
      begin
        Pages.ActivePage := TsHost;
        HostPanel.RefreshHost;
        if pg = 'host-shares' then   {noi18n}
          HostPanel.ShowPage(3)
        else if pg = 'net-apps' then   {noi18n}
          HostPanel.ShowPage(2)
        else if pg = 'connections' then   {noi18n}
          HostPanel.ShowPage(8)
        else if pg = 'listening' then   {noi18n}
          HostPanel.ShowPage(9)
        else if pg = 'net-usage' then   {noi18n}
          HostPanel.ShowPage(10)
        else if pg = 'power' then   {noi18n}
          HostPanel.ShowPage(11)
        else if pg = 'host-nics' then   {noi18n}
          HostPanel.ShowPage(1)
        else if pg = 'wifi' then   {noi18n}
          HostPanel.ShowPage(6)
        else
          HostPanel.ShowPage(0);
      end;
    'tools': Pages.ActivePage := TsTools;   {noi18n}
    'history': Pages.ActivePage := TsHistory;   {noi18n}
    'settings': Pages.ActivePage := TsSettings;   {noi18n}
  end;
end;

procedure TMainForm.TestSetup;
var
  v: string;
begin
  v := EnvUtf8('TNK_TAB');
  if v <> '' then
    Pages.ActivePageIndex := EnsureRange(StrToIntDef(v, 0), 0, Pages.PageCount - 1);
  v := EnvUtf8('TNK_TOOL');
  if v <> '' then
    ToolNav.ActivePage := ToolNav.PageAt(EnsureRange(StrToIntDef(v, 0), 0, ToolNav.Count - 1));
  v := EnvUtf8('TNK_MAC');
  if v <> '' then
  begin
    EMacLookup.Text := v;
    MacLookupClick(nil);
  end;
  // TNK_REF=<mục>: mở Công cụ › Tra cứu tại mục (VD 1.4, 2, 3.3) – chụp ảnh
  v := EnvUtf8('TNK_REF');
  if v <> '' then
  begin
    Pages.ActivePage := TsTools;
    ToolNav.ActivePage := ToolNav.PageAt(ToolNav.Count - 1);
    Application.ProcessMessages;
    RefPanel.GoAnchor(v);
  end;
  v := EnvUtf8('TNK_SETPAGE');
  if v <> '' then
    SetNav.ActivePage := SetNav.PageAt(EnsureRange(StrToIntDef(v, 0), 0, SetNav.Count - 1));
  v := EnvUtf8('TNK_SCANPAGE');
  if (v <> '') and (StrToIntDef(v, 0) >= 0) and (StrToIntDef(v, 0) < ScanNav.Count) then
  begin
    ScanNav.ActivePage := ScanNav.PageAt(StrToIntDef(v, 0));
    RefreshFavList;
  end;
  v := EnvUtf8('TNK_SCANVIEW');   // details · expand · details,expand
  if Pos('expand', v) > 0 then
    ExpandAllClick(nil);
  if Pos('details', v) > 0 then
  begin
    if LvScan.Items.Count > 2 then
      LvScan.Items[2].Selected := True;
    DetailsToggle(nil);
    if (v = 'details,offline') and (Length(FOffline) > 0) then   {noi18n}
      DevInfo.ShowDevice(FOffline[0], '')
    else if Length(FDevs) > 1 then
      DevInfo.ShowDevice(FDevs[1], '');
  end;
  IpamPanel.Recalc;
  v := EnvUtf8('TNK_DEVPAGE');
  if (v <> '') and (StrToIntDef(v, 0) >= 0) and (StrToIntDef(v, 0) < DevNav.Count) then
    DevNav.ActivePage := DevNav.PageAt(StrToIntDef(v, 0));
  v := EnvUtf8('TNK_AUDITPAGE');
  if (v <> '') and (StrToIntDef(v, 0) >= 0) and (StrToIntDef(v, 0) < AudNav.Count) then
    AudNav.ActivePage := AudNav.PageAt(StrToIntDef(v, 0));
  v := EnvUtf8('TNK_MONPAGE');
  if (v <> '') and (StrToIntDef(v, 0) >= 0) and (StrToIntDef(v, 0) < MonNav.Count) then
    MonNav.ActivePage := MonNav.PageAt(StrToIntDef(v, 0));
  v := EnvUtf8('TNK_HOSTPAGE');
  if (v <> '') or (Pages.ActivePage = TsHost) then
  begin
    HostPanel.RefreshHost;
    if HostPanel.Demo then
      HostPanel.StartDiagnose;
    HostPanel.ShowPage(StrToIntDef(v, 0));
  end;
  if EnvUtf8('TNK_TOOL') = '1' then
  begin
    EPortHost.Text := '127.0.0.1';  {noi18n}
    EPortList.Text := '1-10000';  {noi18n}
  end;
  if EnvUtf8('TNK_TOOL') = '2' then
    SubnetClick(nil);
  if (EnvUtf8('TNK_SCAN') <> '') or (EnvUtf8('TNK_DLG') <> '') then
    Application.QueueAsyncCall(@TestAsync, 0);
end;

procedure TMainForm.TestAsync(Data: PtrInt);
var
  v: string;
  cfg: TIpConfig;
  secs: Integer;
begin
  v := EnvUtf8('TNK_SCAN');
  if v <> '' then
  begin
    CTarget.Text := v;
    StartScan;
  end;
  v := EnvUtf8('TNK_DLG');
  if v = 'about' then
    AboutClick(nil)
  else if v = 'edit' then
  begin
    if LvScan.Items.Count > 1 then
      LvScan.Items[1].Selected := True;
    MRename(nil);
  end
  else if v = 'update' then
    ShowUpdateDialog(Self, '9.9.9', '- ' + _('Sơ đồ mạng') + LineEnding + '- ' + _('Giám sát'), True)  {noi18n}
  else if v = 'restart' then
    ShowRestartCountdown(Self, '9.9.9', 10)  {noi18n}
  else if v = 'newmap' then
  begin
    Pages.ActivePage := TsMap;
    MapPanel.NewClick(nil);
  end
  else if v = 'netplan' then
  begin
    Pages.ActivePage := TsMap;
    MapPanel.StructClick(nil);
  end
  else if v = 'export' then
    OpenExport(StrToIntDef(EnvUtf8('TNK_EXPORT'), EF_HTML))
  else if v = 'labels' then
    OpenLabels(DemoLabelDevs, [], lkDevice)
  else if v = 'labels-cable' then
    OpenLabels(DemoLabelDevs, [], lkCable)
  else if (v = 'hostip') and (HostPanel.Host <> nil) and (HostPanel.Host.Primary <> nil) then
  begin
    cfg := AdapterConfig(HostPanel.Host.Primary);
    ShowIpDialog(Self, HostPanel.Host.Primary, cfg, secs);
  end
  else if v = 'logcfg' then
    LogPanel.ShowConfig
  else if v = 'invcfg' then
    InvPanel.ShowConfig
  else if v = 'pro' then
    ShowProActivate(Self)
  else if v = 'invkit' then
    InvPanel.ShowKit;
end;

{ sơ đồ mẫu (TNK_DEMO): router → switch / Wi-Fi → thiết bị }
procedure TMainForm.DemoMap;
var
  m: TNetMap;
  gw, sw, ap, nd: TMapNode;
  i: Integer;
  b: string;
begin
  m := MapPanel.Map;
  m.Clear;
  m.MergeScan(FDevs, CurrentDnsServers, FRoutes);
  { mạng con 192.168.1.0/24 → switch / Wi-Fi → thiết bị }
  gw := m.FindKey('net:192.168.1.0/24');  {noi18n}
  if gw = nil then
    Exit;
  sw := m.AddNode('switch', _('Switch tầng 1'), -1, -1);
  ap := m.AddNode('ap', _('Wi-Fi văn phòng'), -1, -1);
  for i := High(m.Links) downto 0 do
    if m.Links[i].A = gw.Id then
    begin
      b := m.Links[i].B;
      nd := m.Find(b);
      if (nd = nil) or (nd = sw) or (nd = ap) then
        Continue;
      m.DeleteLink(i);
      if (nd.Typ = 'phone') or (nd.Typ = 'iot') then
        m.AddLink(ap.Id, b, 'wifi')
      else
        m.AddLink(sw.Id, b, 'lan');
    end;
  m.AddLink(gw.Id, sw.Id, 'lan');
  m.AddLink(gw.Id, ap.Id, 'lan');
  m.AutoLayout(False);
  m.Modified := False;
  MapPanel.Snapshot;
  MapPanel.Reload;
  MapPanel.DemoList;
end;

end.
