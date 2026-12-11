{ tNetKit – kiểm tra tnk_secaudit + tnk_tls trên dịch vụ giả 127.0.0.x (chạy qua tests/secaudit.sh).
  Build: fpc -O2 -dTNK_CONSOLE -Fusrc -FUlib/test2 -FEbin tests/secaudit.lpr
  Chạy:  bin/secaudit [báo-cáo.html]  → in phát hiện, kết quả RunTlsCheck; mã thoát 1 nếu thiếu / thừa phát hiện. }
program secaudit;

{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX}cthreads, cwstring,{$ENDIF}
  {$IFDEF WINDOWS}Windows,{$ENDIF}
  Classes, SysUtils, tnk_net, tnk_sock, tnk_scan, tnk_secaudit, tnk_tls;

type
  TOut = class
    Lock: TRTLCriticalSection;
    procedure Emit(const V: string);
  end;

procedure TOut.Emit(const V: string);
begin
  EnterCriticalSection(Lock);
  try
    WriteLn(V);
    Flush(Output);   // Output của FPC là theo luồng – đẩy ra ngay để không lẫn thứ tự
  finally
    LeaveCriticalSection(Lock);
  end;
end;

var
  o: TOut;
  devs: TDeviceArray;
  f: TFindingArray;
  opt: TAuditOptions;
  fails, i: Integer;
  stop: Boolean;
  sl: TStringList;
  t0: QWord;

function Dev(const Ip: string): TDevice;
var
  a: TIPv4;
begin
  Result := TDevice.Create;
  StrToIp(Ip, a);
  Result.Ip := a;
  Result.Alive := True;
  Result.PortsScanned := False;   // để AuditDevices tự thử nhanh các cổng liên quan
end;

function Find(const Ip, Code: string; Port: Word; out X: TFinding): Boolean;
var
  k: Integer;
begin
  for k := 0 to High(f) do
    if (f[k].Ip = Ip) and (f[k].Code = Code) and ((Port = 0) or (f[k].Port = Port)) then
    begin
      X := f[k];
      Exit(True);
    end;
  Result := False;
end;

procedure Expect(const Ip, Code: string; Port: Word; Sev: TSeverity; Verified: Boolean);
var
  x: TFinding;
begin
  if not Find(Ip, Code, Port, x) then
  begin
    WriteLn('  FAIL thiếu ', Ip, ' ', Code, ' ', Port);
    Inc(fails);
  end
  else if (x.Severity <> Sev) or (x.Verified <> Verified) then
  begin
    WriteLn('  FAIL ', Ip, ' ', Code, ': mức ', SeverityName(x.Severity), ' / xác nhận ', x.Verified,
      ' (cần ', SeverityName(Sev), ' / ', Verified, ')');
    Inc(fails);
  end
  else
    WriteLn('  ok   ', Ip, ' ', Code, ' ', Port, ' [', SeverityName(Sev), ']');
end;

procedure NotExpect(const Ip, Code: string);
var
  x: TFinding;
begin
  if Find(Ip, Code, 0, x) then
  begin
    WriteLn('  FAIL thừa ', Ip, ' ', Code);
    Inc(fails);
  end
  else
    WriteLn('  ok   ', Ip, ' không có ', Code);
end;

procedure CheckEq(const What: string; A, B: Boolean);
begin
  if A = B then
    WriteLn('  ok   ', What)
  else
  begin
    WriteLn('  FAIL ', What);
    Inc(fails);
  end;
end;

begin
  SetMultiByteConversionCodePage(CP_UTF8);
  {$IFDEF WINDOWS}
  SetConsoleOutputCP(CP_UTF8);
  {$ENDIF}
  fails := 0;
  o := TOut.Create;
  InitCriticalSection(o.Lock);
  SockInit;

  // ---- hàm phụ của tnk_tls ----
  WriteLn('== TlsNameMatch');
  CheckEq('*.lab.local khớp a.lab.local', TlsNameMatch('a.lab.local', '*.lab.local'), True);
  CheckEq('*.lab.local không khớp a.b.lab.local', TlsNameMatch('a.b.lab.local', '*.lab.local'), False);
  CheckEq('*.lab.local không khớp lab.local', TlsNameMatch('lab.local', '*.lab.local'), False);
  CheckEq('*.local không khớp IP', TlsNameMatch('127.0.0.1', '*.0.0.1'), False);
  CheckEq('chữ hoa / thường', TlsNameMatch('Test.Lab.Local', 'test.lab.local'), True);

  // ---- kiểm tra an toàn ----
  WriteLn('== AuditDevices');
  SetLength(devs, 3);
  devs[0] := Dev('127.0.0.2');
  devs[1] := Dev('127.0.0.3');
  devs[1].HostName := 'tls.lab.local';
  devs[2] := Dev('127.0.0.4');
  opt := DefaultAuditOptions;
  opt.TimeoutMs := 2000;
  stop := False;
  t0 := GetTickCount64;
  f := AuditDevices(devs, opt, @o.Emit, @stop);
  WriteLn('  (', Length(f), ' phát hiện, ', (GetTickCount64 - t0) div 1000, ' giây)');
  for i := 0 to High(f) do
    WriteLn(Format('  - %-15s %5d %-14s %-10s %s', [f[i].Ip, f[i].Port, f[i].Code, SeverityName(f[i].Severity),
      f[i].Title]));

  Expect('127.0.0.2', 'REDIS_NOAUTH', 6379, svHigh, True);
  Expect('127.0.0.2', 'VNC_NOAUTH', 5900, svHigh, True);
  Expect('127.0.0.2', 'SMB1', 445, svHigh, True);
  Expect('127.0.0.2', 'DOCKER_API', 2375, svHigh, True);
  Expect('127.0.0.2', 'ELASTIC_OPEN', 9200, svMedium, True);
  Expect('127.0.0.2', 'TELNET', 23, svHigh, True);
  Expect('127.0.0.2', 'FTP', 21, svMedium, True);
  Expect('127.0.0.2', 'MEMCACHED', 11211, svMedium, True);
  Expect('127.0.0.2', 'DB_EXPOSED', 27017, svMedium, False);
  Expect('127.0.0.2', 'HTTP_ONLY', 8080, svLow, False);
  Expect('127.0.0.2', 'OLD_SW', 21, svMedium, False);     // vsFTPd 2.3.4
  Expect('127.0.0.2', 'OLD_SW', 22, svMedium, False);     // OpenSSH 7.2
  Expect('127.0.0.2', 'OLD_SW', 8080, svMedium, False);   // Apache/2.2
  Expect('127.0.0.2', 'SSH', 22, svInfo, True);

  Expect('127.0.0.3', 'TLS_EXPIRING', 443, svMedium, True);
  Expect('127.0.0.3', 'TLS_SELFSIGNED', 443, svLow, True);
  Expect('127.0.0.3', 'TLS_OLD', 443, svMedium, True);
  Expect('127.0.0.3', 'TLS_WEAKSIG', 443, svMedium, True);
  Expect('127.0.0.3', 'TLS_WEAKKEY', 443, svMedium, True);
  Expect('127.0.0.3', 'TLS_SELFSIGNED', 8443, svLow, True);   // TLS 1.3 – chứng chỉ đọc qua curl
  NotExpect('127.0.0.3', 'TLS_EXPIRED');

  Expect('127.0.0.4', 'REDIS', 6379, svInfo, True);
  Expect('127.0.0.4', 'VNC', 5900, svLow, True);
  Expect('127.0.0.4', 'RDP', 3389, svLow, False);
  Expect('127.0.0.4', 'TLS_EXPIRED', 443, svHigh, True);
  NotExpect('127.0.0.4', 'SMB1');
  NotExpect('127.0.0.4', 'REDIS_NOAUTH');
  NotExpect('127.0.0.4', 'VNC_NOAUTH');

  WriteLn('== điểm');
  WriteLn('  127.0.0.2: ', DeviceScore(f, '127.0.0.2'), ' ', GradeOf(DeviceScore(f, '127.0.0.2')));
  WriteLn('  127.0.0.4: ', DeviceScore(f, '127.0.0.4'), ' ', GradeOf(DeviceScore(f, '127.0.0.4')));
  CheckEq('máy nhiều vấn đề điểm F', GradeOf(DeviceScore(f, '127.0.0.2')) = 'F', True);
  CheckEq('máy không có phát hiện = 100', DeviceScore(f, '10.9.9.9') = 100, True);

  if ParamCount >= 1 then
  begin
    sl := TStringList.Create;
    try
      sl.Text := '<!DOCTYPE html><html><head><meta charset="utf-8"></head><body>' + FindingsHtml(f) + '</body></html>';
      sl.SaveToFile(ParamStr(1));
    finally
      sl.Free;
    end;
  end;

  // ---- dừng giữa chừng ----
  WriteLn('== Stop');
  stop := True;
  f := AuditDevices(devs, opt, nil, @stop);
  CheckEq('Stop = True → không chạy', Length(f) = 0, True);

  // ---- RunTlsCheck ----
  WriteLn('== RunTlsCheck 127.0.0.3:443');
  RunTlsCheck('127.0.0.3:443', @o.Emit);
  WriteLn('== RunTlsCheck https://127.0.0.3:8443/ (chỉ TLS 1.3)');
  RunTlsCheck('https://127.0.0.3:8443/abc', @o.Emit);
  WriteLn('== RunTlsCheck 127.0.0.4');
  RunTlsCheck('127.0.0.4', @o.Emit);
  WriteLn('== RunTlsCheck 127.0.0.2:6379 (không phải TLS)');
  RunTlsCheck('127.0.0.2:6379', @o.Emit);

  // ---- dòng lệnh ----
  WriteLn('== RunAudit');
  stop := False;
  RunAudit(devs, @o.Emit, @stop);

  for i := 0 to High(devs) do
    devs[i].Free;
  WriteLn;
  if fails = 0 then
    WriteLn('ALL OK')
  else
    WriteLn(fails, ' FAIL');
  ExitCode := Ord(fails > 0);
end.
