{ tNetKit – chạy agent kiểm kê dưới dạng Windows service (`tNetKit-agent.exe --inv-service`, cài bằng MSI /
  install-agent.ps1). Cách làm an toàn với RTL Free Pascal: vòng lặp agent chạy trên một TThread tạo TRƯỚC khi gọi
  StartServiceCtrlDispatcher; ServiceMain / Handler (luồng do Windows tạo) chỉ gọi WinAPI, không dùng chuỗi Pascal.
  Hệ khác: RunService trả False ngay. Không phụ thuộc LCL. }
unit tnk_winsvc;

{$mode objfpc}{$H+}

interface

type
  TSvcBody = procedure;

var
  { True khi Windows yêu cầu dừng dịch vụ (vòng lặp agent kiểm tra trong lúc chờ) }
  SvcStopRequested: Boolean = False;

{ chạy Body như một dịch vụ tên Name; False nếu không được Windows (SCM) khởi động }
function RunService(const Name: string; Body: TSvcBody): Boolean;

implementation

{$IFDEF WINDOWS}
uses
  Windows, Classes, SysUtils;

type
  TSvcStatus = record
    dwServiceType, dwCurrentState, dwControlsAccepted, dwWin32ExitCode, dwServiceSpecificExitCode,
      dwCheckPoint, dwWaitHint: DWORD;
  end;
  TSvcTableEntry = record
    lpServiceName: PWideChar;
    lpServiceProc: Pointer;
  end;

const
  SVC_WIN32_OWN_PROCESS = $10;
  SVC_STOPPED = 1;
  SVC_START_PENDING = 2;
  SVC_STOP_PENDING = 3;
  SVC_RUNNING = 4;
  SVC_ACCEPT_STOP = 1;
  SVC_ACCEPT_SHUTDOWN = 4;
  SVC_CONTROL_STOP = 1;
  SVC_CONTROL_INTERROGATE = 4;
  SVC_CONTROL_SHUTDOWN = 5;

function StartServiceCtrlDispatcherW(lpServiceStartTable: Pointer): BOOL; stdcall; external 'advapi32.dll';
function RegisterServiceCtrlHandlerExW(lpServiceName: PWideChar; lpHandlerProc: Pointer;
  lpContext: Pointer): THandle; stdcall; external 'advapi32.dll';
function SetServiceStatus(hServiceStatus: THandle; var lpServiceStatus: TSvcStatus): BOOL; stdcall;
  external 'advapi32.dll';

type
  TBodyThread = class(TThread)
  private
    FBody: TSvcBody;
  protected
    procedure Execute; override;
  end;

var
  GName: array[0..63] of WideChar;
  GHandle: THandle = 0;
  GStatus: TSvcStatus;
  GStarted: THandle = 0;    // sự kiện: SCM đã gọi ServiceMain
  GDone: THandle = 0;       // sự kiện: vòng lặp agent đã kết thúc

procedure SetState(State: DWORD);
begin
  GStatus.dwServiceType := SVC_WIN32_OWN_PROCESS;
  GStatus.dwCurrentState := State;
  if State = SVC_RUNNING then
    GStatus.dwControlsAccepted := SVC_ACCEPT_STOP or SVC_ACCEPT_SHUTDOWN
  else
    GStatus.dwControlsAccepted := 0;
  GStatus.dwWin32ExitCode := 0;
  GStatus.dwServiceSpecificExitCode := 0;
  if (State = SVC_START_PENDING) or (State = SVC_STOP_PENDING) then
  begin
    Inc(GStatus.dwCheckPoint);
    GStatus.dwWaitHint := 30000;
  end
  else
  begin
    GStatus.dwCheckPoint := 0;
    GStatus.dwWaitHint := 0;
  end;
  if GHandle <> 0 then
    SetServiceStatus(GHandle, GStatus);
end;

function Handler(dwControl, dwEventType: DWORD; lpEventData, lpContext: Pointer): DWORD; stdcall;
begin
  case dwControl of
    SVC_CONTROL_STOP, SVC_CONTROL_SHUTDOWN:
      begin
        SvcStopRequested := True;
        SetState(SVC_STOP_PENDING);
      end;
    SVC_CONTROL_INTERROGATE:
      SetServiceStatus(GHandle, GStatus);
  end;
  Result := NO_ERROR;
end;

procedure ServiceMain(dwArgc: DWORD; lpszArgv: Pointer); stdcall;
begin
  GHandle := RegisterServiceCtrlHandlerExW(@GName[0], @Handler, nil);
  if GHandle = 0 then
    Exit;
  SetState(SVC_START_PENDING);
  SetEvent(GStarted);
  SetState(SVC_RUNNING);
  WaitForSingleObject(GDone, INFINITE);
  SetState(SVC_STOPPED);
end;

procedure TBodyThread.Execute;
begin
  { chờ SCM gọi ServiceMain; không được khởi động như dịch vụ thì dispatcher trả lỗi và tiến trình thoát }
  if WaitForSingleObject(GStarted, 60000) = WAIT_OBJECT_0 then
  try
    FBody();
  except
  end;
  SetEvent(GDone);
end;

function RunService(const Name: string; Body: TSvcBody): Boolean;
var
  tbl: array[0..1] of TSvcTableEntry;
  w: UnicodeString;
  th: TBodyThread;
begin
  w := UnicodeString(Name);
  FillChar(GName, SizeOf(GName), 0);
  if Length(w) > 63 then
    SetLength(w, 63);
  if Length(w) > 0 then
    Move(w[1], GName[0], Length(w) * SizeOf(WideChar));
  GStarted := CreateEvent(nil, True, False, nil);
  GDone := CreateEvent(nil, True, False, nil);
  th := TBodyThread.Create(True);
  th.FBody := Body;
  th.FreeOnTerminate := False;
  th.Start;
  tbl[0].lpServiceName := @GName[0];
  tbl[0].lpServiceProc := @ServiceMain;
  tbl[1].lpServiceName := nil;
  tbl[1].lpServiceProc := nil;
  Result := StartServiceCtrlDispatcherW(@tbl[0]);
  if not Result then
  begin
    SvcStopRequested := True;
    SetEvent(GStarted);   // cho luồng thoát ngay (Body thấy SvcStopRequested)
  end;
  th.WaitFor;
  th.Free;
  CloseHandle(GStarted);
  CloseHandle(GDone);
end;

{$ELSE}

function RunService(const Name: string; Body: TSvcBody): Boolean;
begin
  Result := False;
end;

{$ENDIF}

end.
