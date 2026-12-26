{ tNetKit – máy nhận lưu lượng (flow collector): router / switch / tường lửa GỬI thống kê lưu lượng về tNetKit – không bắt gói,
  không cần quyền quản trị (cổng > 1024):
  - NetFlow v5 (bản ghi cố định 48 byte), NetFlow v9 (RFC 3954, theo template), IPFIX (RFC 7011, theo template, IE theo IANA)
    – cổng UDP 2055 mặc định;
  - sFlow v5 (sflow.org) – mẫu gói (flow sample / expanded flow sample, bản ghi raw packet header Ethernet → IPv4) nhân với tỉ lệ
    lấy mẫu – cổng UDP 6343 mặc định.
  Gộp: máy dùng nhiều nhất (nguồn / đích), cặp trao đổi, ứng dụng (giao thức / cổng), lưu lượng từng phút (60 phút gần nhất),
  thiết bị gửi (exporter). Miễn phí: 1 thiết bị gửi, xem trực tiếp; Pro (pfFlow): nhiều thiết bị gửi + lưu tổng hợp từng giờ
  (flows/flow-YYYY-MM-DD.jsonl). Không LCL. }
unit tnk_flow;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, SyncObjs, Math, StrUtils, DateUtils, fpjson, jsonparser, tnk_net, tnk_sock;

const
  FLOW_NF_PORT = 2055;
  FLOW_SF_PORT = 6343;
  FLOW_TOP = 20;

type
  TFlowRec = record
    Src, Dst: TIPv4;
    SPort, DPort: Word;
    Proto: Byte;
    Bytes, Pkts: Int64;
  end;
  TFlowRecs = array of TFlowRec;

  TFlowTop = record
    Key: string;                // "192.168.1.20" · "192.168.1.20 ↔ 1.1.1.1" · "TCP/443"
    Bytes, Pkts: Int64;
  end;
  TFlowTops = array of TFlowTop;

  TFlowExporter = record
    Ip: TIPv4;
    Kind: string;               // NetFlow v5 / v9 · IPFIX · sFlow
    Packets, Records: Int64;
    Last: TDateTime;
    Accepted: Boolean;          // False = bỏ qua (bản miễn phí chỉ nhận 1 thiết bị gửi)
  end;
  TFlowExporters = array of TFlowExporter;

  TFlowSnapshot = record
    Since: TDateTime;
    Listening, Errors: string;
    TotalBytes, TotalPkts: Int64;
    Minutes: array[0..59] of Int64;   // byte mỗi phút, [59] = phút hiện tại
    Src, Dst, Conv, Apps: TFlowTops;
    Exporters: TFlowExporters;
    Dropped: Int64;             // gói từ thiết bị gửi chưa được nhận (miễn phí)
    NoTemplate: Int64;          // dữ liệu v9 / IPFIX chưa có template
  end;

  TFlowCfg = record
    On: Boolean;
    NfPort, SfPort: Integer;
  end;

  TCounter = class
    Bytes, Pkts: Int64;
  end;

  TFlowAgg = class
  private
    FList: TStringList;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Add(const Key: string; B, P: Int64);
    procedure Clear;
    function Top(N: Integer): TFlowTops;
  end;

  TFlowCollector = class(TThread)
  private
    FCs: TCriticalSection;
    FNf, FSf: TSock;
    FSrc, FDst, FConv, FApps: TFlowAgg;
    FHSrc, FHDst, FHConv, FHApps: TFlowAgg;   // giờ hiện tại (để lưu tổng hợp giờ)
    FHourBytes: Int64;
    FHour: Integer;
    FExp: TFlowExporters;
    FTemplates: TStringList;    // "exporter/domain/id" → định nghĩa "type:len,type:len,…"
    FMin: array[0..59] of Int64;
    FMinStamp: Int64;           // số phút (Unix) ứng với FMin[59]
    FTotalB, FTotalP, FDropped, FNoTpl: Int64;
    FSince: TDateTime;
    FListen, FErrors: string;
    FMulti, FKeep: Boolean;
    procedure ShiftMinutes;
    function ExporterOk(Ip: TIPv4; const Kind: string; Recs: Integer): Boolean;
    procedure AddRecs(const R: TFlowRecs);
    procedure HandleNf(const Pkt: RawByteString; From: TIPv4);
    procedure HandleSf(const Pkt: RawByteString; From: TIPv4);
    procedure FlushHour;
  protected
    procedure Execute; override;
  public
    { Multi = nhận nhiều thiết bị gửi; Keep = lưu tổng hợp từng giờ (cả hai là Pro) }
    constructor Create(const Cfg: TFlowCfg; Multi, Keep: Boolean);
    destructor Destroy; override;
    function Snapshot: TFlowSnapshot;
    procedure Reset;
    { cho thử nghiệm / dòng lệnh: xử lý một gói như vừa nhận }
    procedure Feed(const Pkt: RawByteString; From: TIPv4; SFlow: Boolean);
  end;

function FlowCfgFile: string;
function LoadFlowCfg: TFlowCfg;
procedure SaveFlowCfg(const C: TFlowCfg);
function FlowBytesText(B: Int64): string;
function FlowText(const S: TFlowSnapshot; TopN: Integer = 10): string;
function FlowJson(const S: TFlowSnapshot): string;
function DemoFlow: TFlowSnapshot;
{ dựng gói NetFlow v5 (thử nghiệm: --send-flow, e2e) }
function BuildNf5(const R: TFlowRecs): RawByteString;
{ đọc tệp tổng hợp theo giờ của một ngày (Pro) }
function FlowHistoryText(Day: TDateTime): string;

implementation

uses
  tnk_i18n, tnk_sys, tnk_model;

{ ---------------------------------------------------------------- tiện ích }

function U8(const P: RawByteString; O: Integer): Integer; inline;
begin
  Result := Ord(P[O + 1]);
end;

function U16(const P: RawByteString; O: Integer): Integer;
begin
  Result := (Ord(P[O + 1]) shl 8) or Ord(P[O + 2]);
end;

function U32(const P: RawByteString; O: Integer): Int64;
begin
  Result := (Int64(Ord(P[O + 1])) shl 24) or (Ord(P[O + 2]) shl 16) or (Ord(P[O + 3]) shl 8) or Ord(P[O + 4]);
end;

function UN(const P: RawByteString; O, N: Integer): Int64;
var
  i: Integer;
begin
  Result := 0;
  for i := 0 to Min(N, 8) - 1 do
    Result := (Result shl 8) or Ord(P[O + i + 1]);
end;

function W16(V: Integer): RawByteString;
begin
  Result := Chr((V shr 8) and $FF) + Chr(V and $FF);
end;

function W32(V: Int64): RawByteString;
begin
  Result := Chr((V shr 24) and $FF) + Chr((V shr 16) and $FF) + Chr((V shr 8) and $FF) + Chr(V and $FF);
end;

function ProtoName(P: Byte): string;
begin
  case P of
    1: Result := 'ICMP';  {noi18n}
    6: Result := 'TCP';  {noi18n}
    17: Result := 'UDP';  {noi18n}
    47: Result := 'GRE';  {noi18n}
    50: Result := 'ESP';  {noi18n}
    58: Result := 'ICMPv6';  {noi18n}
  else
    Result := 'IP/' + IntToStr(P);  {noi18n}
  end;
end;

function AppKey(const R: TFlowRec): string;
var
  p: Word;
begin
  if (R.Proto <> 6) and (R.Proto <> 17) then
    Exit(ProtoName(R.Proto));
  // cổng dịch vụ = cổng nhỏ hơn (thường là cổng máy chủ)
  if (R.DPort <> 0) and ((R.DPort < R.SPort) or (R.SPort = 0)) then
    p := R.DPort
  else
    p := R.SPort;
  Result := ProtoName(R.Proto) + '/' + IntToStr(p);
end;

function FlowBytesText(B: Int64): string;
begin
  if B >= Int64(1000000000) then
    Result := FormatFloat('0.0#', B / 1e9) + ' GB'  {noi18n}
  else if B >= 1000000 then
    Result := FormatFloat('0.#', B / 1e6) + ' MB'  {noi18n}
  else if B >= 1000 then
    Result := FormatFloat('0', B / 1e3) + ' kB'  {noi18n}
  else
    Result := IntToStr(B) + ' B';  {noi18n}
end;

{ ---------------------------------------------------------------- cấu hình }

function FlowCfgFile: string;
begin
  Result := IncludeTrailingPathDelimiter(DataDir) + 'flow.json';  {noi18n}
end;

function LoadFlowCfg: TFlowCfg;
var
  sl: TStringList;
  d: TJSONData;
begin
  Result.On := False;
  Result.NfPort := FLOW_NF_PORT;
  Result.SfPort := FLOW_SF_PORT;
  if not FileExists(FlowCfgFile) then
    Exit;
  sl := TStringList.Create;
  d := nil;
  try
    try
      sl.LoadFromFile(FlowCfgFile);
      d := GetJSON(sl.Text);
      if d is TJSONObject then
      begin
        Result.On := TJSONObject(d).Get('on', False);  {noi18n}
        Result.NfPort := TJSONObject(d).Get('netflowPort', FLOW_NF_PORT);  {noi18n}
        Result.SfPort := TJSONObject(d).Get('sflowPort', FLOW_SF_PORT);  {noi18n}
      end;
    except
    end;
  finally
    d.Free;
    sl.Free;
  end;
end;

procedure SaveFlowCfg(const C: TFlowCfg);
var
  o: TJSONObject;
begin
  o := TJSONObject.Create;
  try
    o.Add('on', C.On);  {noi18n}
    o.Add('netflowPort', C.NfPort);  {noi18n}
    o.Add('sflowPort', C.SfPort);  {noi18n}
    WriteText(FlowCfgFile, o.FormatJSON);
  finally
    o.Free;
  end;
end;

{ ---------------------------------------------------------------- gộp }

const
  FLOW_OTHER = '…';  {noi18n}
  FLOW_MAX_EXP = 256;   // số nguồn gửi ghi nhận tối đa (gói giả nguồn không làm danh sách phình mãi)
  FLOW_MAX_REC_BYTES = Int64(1) shl 42;   // 4 TB một bản ghi – lớn hơn thì là dữ liệu hỏng

constructor TFlowAgg.Create;
begin
  FList := TStringList.Create;
  FList.Sorted := True;
  FList.Duplicates := dupIgnore;
  FList.OwnsObjects := True;
end;

destructor TFlowAgg.Destroy;
begin
  FList.Free;
  inherited Destroy;
end;

procedure TFlowAgg.Add(const Key: string; B, P: Int64);
var
  i: Integer;
  c: TCounter;
begin
  if not FList.Find(Key, i) then
  begin
    // giới hạn bộ nhớ: gộp phần dư vào "…" – chính mục "…" luôn được tạo (trước đây gọi lại Add('…') khi đã đầy
    // mà "…" chưa có → đệ quy vô hạn, tràn ngăn xếp luồng máy nhận)
    if (FList.Count >= 50000) and (Key <> FLOW_OTHER) then
    begin
      Add(FLOW_OTHER, B, P);
      Exit;
    end;
    c := TCounter.Create;
    i := FList.AddObject(Key, c);
  end;
  c := TCounter(FList.Objects[i]);
  Inc(c.Bytes, B);
  Inc(c.Pkts, P);
end;

procedure TFlowAgg.Clear;
begin
  FList.Clear;
end;

function TFlowAgg.Top(N: Integer): TFlowTops;
var
  i, j, k: Integer;
  t: TFlowTop;
begin
  Result := nil;
  for i := 0 to FList.Count - 1 do
  begin
    t.Key := FList[i];
    t.Bytes := TCounter(FList.Objects[i]).Bytes;
    t.Pkts := TCounter(FList.Objects[i]).Pkts;
    // chèn vào danh sách giảm dần, giữ N
    k := Length(Result);
    while (k > 0) and (Result[k - 1].Bytes < t.Bytes) do
      Dec(k);
    if k >= N then
      Continue;
    if Length(Result) < N then
      SetLength(Result, Length(Result) + 1);
    for j := High(Result) downto k + 1 do
      Result[j] := Result[j - 1];
    Result[k] := t;
  end;
end;

{ ---------------------------------------------------------------- máy nhận }

constructor TFlowCollector.Create(const Cfg: TFlowCfg; Multi, Keep: Boolean);
var
  err: string;
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FCs := TCriticalSection.Create;
  FSrc := TFlowAgg.Create;
  FDst := TFlowAgg.Create;
  FConv := TFlowAgg.Create;
  FApps := TFlowAgg.Create;
  FHSrc := TFlowAgg.Create;
  FHDst := TFlowAgg.Create;
  FHConv := TFlowAgg.Create;
  FHApps := TFlowAgg.Create;
  FTemplates := TStringList.Create;
  FMulti := Multi;
  FKeep := Keep;
  FSince := Now;
  FHour := HourOf(Now);
  FMinStamp := DateTimeToUnix(Now) div 60;
  FNf := BAD_SOCK;
  FSf := BAD_SOCK;
  if Cfg.NfPort > 0 then
  begin
    FNf := UdpBind(0, Cfg.NfPort, err);
    if FNf <> BAD_SOCK then
      FListen := 'NetFlow / IPFIX UDP ' + IntToStr(Cfg.NfPort)  {noi18n}
    else
      FErrors := 'UDP ' + IntToStr(Cfg.NfPort) + ': ' + err;  {noi18n}
  end;
  if Cfg.SfPort > 0 then
  begin
    FSf := UdpBind(0, Cfg.SfPort, err);
    if FSf <> BAD_SOCK then
      FListen := FListen + IfThen(FListen <> '', ' · ', '') + 'sFlow UDP ' + IntToStr(Cfg.SfPort)  {noi18n}
    else
      FErrors := FErrors + IfThen(FErrors <> '', LineEnding, '') + 'UDP ' + IntToStr(Cfg.SfPort) + ': ' + err;  {noi18n}
  end;
end;

destructor TFlowCollector.Destroy;
begin
  SockClose(FNf);
  SockClose(FSf);
  FSrc.Free;
  FDst.Free;
  FConv.Free;
  FApps.Free;
  FHSrc.Free;
  FHDst.Free;
  FHConv.Free;
  FHApps.Free;
  FTemplates.Free;
  FCs.Free;
  inherited Destroy;
end;

procedure TFlowCollector.ShiftMinutes;
var
  now_, d, i: Int64;
begin
  now_ := DateTimeToUnix(Now) div 60;
  d := now_ - FMinStamp;
  if d <= 0 then
    Exit;
  if d >= 60 then
    FillChar(FMin, SizeOf(FMin), 0)
  else
  begin
    for i := 0 to 59 - d do
      FMin[i] := FMin[i + d];
    for i := 60 - d to 59 do
      FMin[i] := 0;
  end;
  FMinStamp := now_;
end;

function TFlowCollector.ExporterOk(Ip: TIPv4; const Kind: string; Recs: Integer): Boolean;
var
  i, acc: Integer;
begin
  acc := 0;
  for i := 0 to High(FExp) do
  begin
    if FExp[i].Accepted then
      Inc(acc);
    if FExp[i].Ip = Ip then
    begin
      Inc(FExp[i].Packets);
      Inc(FExp[i].Records, Recs);
      FExp[i].Last := Now;
      FExp[i].Kind := Kind;
      Exit(FExp[i].Accepted);
    end;
  end;
  if Length(FExp) >= FLOW_MAX_EXP then
    Exit(False);
  SetLength(FExp, Length(FExp) + 1);
  i := High(FExp);
  FExp[i].Ip := Ip;
  FExp[i].Kind := Kind;
  FExp[i].Packets := 1;
  FExp[i].Records := Recs;
  FExp[i].Last := Now;
  FExp[i].Accepted := FMulti or (acc = 0);
  Result := FExp[i].Accepted;
end;

procedure TFlowCollector.AddRecs(const R: TFlowRecs);
var
  i: Integer;
  a, b, ck: string;
begin
  ShiftMinutes;
  if HourOf(Now) <> FHour then
    FlushHour;
  for i := 0 to High(R) do
  begin
    // bỏ bản ghi vô lý (gói hỏng / giả: bộ đếm 8 byte × tỉ lệ lấy mẫu) – tổng Int64 không tràn thành số âm
    if (R[i].Bytes <= 0) or (R[i].Bytes > FLOW_MAX_REC_BYTES) or (R[i].Pkts < 0) or (R[i].Pkts > FLOW_MAX_REC_BYTES) then
      Continue;
    a := IpToStr(R[i].Src);
    b := IpToStr(R[i].Dst);
    if R[i].Src <= R[i].Dst then
      ck := a + ' ↔ ' + b  {noi18n}
    else
      ck := b + ' ↔ ' + a;  {noi18n}
    FSrc.Add(a, R[i].Bytes, R[i].Pkts);
    FDst.Add(b, R[i].Bytes, R[i].Pkts);
    FConv.Add(ck, R[i].Bytes, R[i].Pkts);
    FApps.Add(AppKey(R[i]), R[i].Bytes, R[i].Pkts);
    if FKeep then
    begin
      FHSrc.Add(a, R[i].Bytes, R[i].Pkts);
      FHDst.Add(b, R[i].Bytes, R[i].Pkts);
      FHConv.Add(ck, R[i].Bytes, R[i].Pkts);
      FHApps.Add(AppKey(R[i]), R[i].Bytes, R[i].Pkts);
      Inc(FHourBytes, R[i].Bytes);
    end;
    Inc(FTotalB, R[i].Bytes);
    Inc(FTotalP, R[i].Pkts);
    Inc(FMin[59], R[i].Bytes);
  end;
end;

function TopsJson(const T: TFlowTops): TJSONArray;
var
  i: Integer;
  e: TJSONObject;
begin
  Result := TJSONArray.Create;
  for i := 0 to High(T) do
  begin
    e := TJSONObject.Create;
    e.Add('key', T[i].Key);  {noi18n}
    e.Add('bytes', T[i].Bytes);  {noi18n}
    e.Add('pkts', T[i].Pkts);  {noi18n}
    Result.Add(e);
  end;
end;

procedure TFlowCollector.FlushHour;
var
  o: TJSONObject;
  dir, fn: string;
  f: TextFile;
begin
  if FKeep and (FHourBytes > 0) then
  begin
    o := TJSONObject.Create;
    try
      o.Add('hour', FormatDateTime('yyyy"-"mm"-"dd"T"hh":00"', IncHour(Now, -1)));  {noi18n}
      o.Add('bytes', FHourBytes);  {noi18n}
      o.Add('src', TopsJson(FHSrc.Top(FLOW_TOP)));  {noi18n}
      o.Add('dst', TopsJson(FHDst.Top(FLOW_TOP)));  {noi18n}
      o.Add('conv', TopsJson(FHConv.Top(FLOW_TOP)));  {noi18n}
      o.Add('apps', TopsJson(FHApps.Top(FLOW_TOP)));  {noi18n}
      dir := IncludeTrailingPathDelimiter(DataDir) + 'flows';  {noi18n}
      ForceDirectories(dir);
      fn := IncludeTrailingPathDelimiter(dir) + 'flow-' + FormatDateTime('yyyy"-"mm"-"dd', IncHour(Now, -1)) + '.jsonl';  {noi18n}
      try
        AssignFile(f, fn);
        if FileExists(fn) then
          Append(f)
        else
          Rewrite(f);
        WriteLn(f, o.AsJSON);
        CloseFile(f);
      except
      end;
    finally
      o.Free;
    end;
  end;
  FHSrc.Clear;
  FHDst.Clear;
  FHConv.Clear;
  FHApps.Clear;
  FHourBytes := 0;
  FHour := HourOf(Now);
end;

{ NetFlow v5 / v9 / IPFIX }
procedure TFlowCollector.HandleNf(const Pkt: RawByteString; From: TIPv4);
var
  ver, cnt, i, off, n, setId, setLen, setEnd, tid, fc, j, typ, len, recLen, p, sampling: Integer;
  r: TFlowRecs;
  rec: TFlowRec;
  key, def, kind: string;
  domain: Int64;
  defs: TStringList;
  ipfix, cut: Boolean;
  fields: array of record T, L: Integer; end;

  procedure ParseDef(const D: string);
  var
    parts: TStringList;
    q: Integer;
  begin
    parts := TStringList.Create;
    try
      parts.Delimiter := ',';
      parts.StrictDelimiter := True;
      parts.DelimitedText := D;
      SetLength(fields, parts.Count);
      for q := 0 to parts.Count - 1 do
      begin
        fields[q].T := StrToIntDef(Copy(parts[q], 1, Pos(':', parts[q]) - 1), 0);
        fields[q].L := StrToIntDef(Copy(parts[q], Pos(':', parts[q]) + 1, 9), 0);
      end;
    finally
      parts.Free;
    end;
  end;

begin
  if Length(Pkt) < 16 then
    Exit;
  ver := U16(Pkt, 0);
  r := nil;
  if ver = 5 then
  begin
    cnt := U16(Pkt, 2);
    if (cnt < 1) or (cnt > 30) or (Length(Pkt) < 24 + cnt * 48) then
      Exit;
    sampling := U16(Pkt, 22) and $3FFF;
    if sampling < 1 then
      sampling := 1;
    FCs.Enter;
    try
      if not ExporterOk(From, 'NetFlow v5', cnt) then  {noi18n}
      begin
        Inc(FDropped);
        Exit;
      end;
      SetLength(r, cnt);
      for i := 0 to cnt - 1 do
      begin
        off := 24 + i * 48;
        r[i].Src := TIPv4(U32(Pkt, off));
        r[i].Dst := TIPv4(U32(Pkt, off + 4));
        r[i].Pkts := U32(Pkt, off + 16) * sampling;
        r[i].Bytes := U32(Pkt, off + 20) * sampling;
        r[i].SPort := U16(Pkt, off + 32);
        r[i].DPort := U16(Pkt, off + 34);
        r[i].Proto := U8(Pkt, off + 38);
      end;
      AddRecs(r);
    finally
      FCs.Leave;
    end;
    Exit;
  end;
  if (ver <> 9) and (ver <> 10) then
    Exit;
  ipfix := ver = 10;
  if ipfix then
  begin
    off := 16;
    domain := U32(Pkt, 12);
    kind := 'IPFIX';  {noi18n}
  end
  else
  begin
    if Length(Pkt) < 20 then
      Exit;
    off := 20;
    domain := U32(Pkt, 16);
    kind := 'NetFlow v9';  {noi18n}
  end;
  FCs.Enter;
  try
    if not ExporterOk(From, kind, 0) then
    begin
      Inc(FDropped);
      Exit;
    end;
    defs := FTemplates;
    while off + 4 <= Length(Pkt) do
    begin
      setId := U16(Pkt, off);
      setLen := U16(Pkt, off + 2);
      if (setLen < 4) or (off + setLen > Length(Pkt)) then
        Break;
      setEnd := off + setLen;
      p := off + 4;
      if (setId = 0) or (setId = 2) then
      begin
        // template set (v9: 0 · IPFIX: 2)
        while p + 4 <= setEnd do
        begin
          tid := U16(Pkt, p);
          fc := U16(Pkt, p + 2);
          Inc(p, 4);
          def := '';
          for j := 1 to fc do
          begin
            if p + 4 > setEnd then
              Break;
            typ := U16(Pkt, p);
            len := U16(Pkt, p + 2);
            Inc(p, 4);
            if ipfix and (typ and $8000 <> 0) then
            begin
              typ := 0;   // trường riêng của hãng (enterprise) – bỏ qua nội dung
              Inc(p, 4);
            end;
            def := def + IfThen(def <> '', ',', '') + IntToStr(typ) + ':' + IntToStr(len);
          end;
          key := IntToStr(From) + '/' + IntToStr(domain) + '/' + IntToStr(tid);
          j := defs.IndexOfName(key);
          if j >= 0 then
            defs.ValueFromIndex[j] := def
          else
            defs.Add(key + '=' + def);
        end;
      end
      else if setId >= 256 then
      begin
        key := IntToStr(From) + '/' + IntToStr(domain) + '/' + IntToStr(setId);
        def := defs.Values[key];
        if def = '' then
          Inc(FNoTpl)
        else
        begin
          ParseDef(def);
          recLen := 0;
          for j := 0 to High(fields) do
            if fields[j].L = 65535 then
              recLen := -1
            else if recLen >= 0 then
              Inc(recLen, fields[j].L);
          n := 0;
          while (p < setEnd) and ((recLen < 0) or (p + recLen <= setEnd)) and (n < 2000) do
          begin
            if recLen = 0 then
              Break;
            rec := Default(TFlowRec);
            sampling := 1;
            cut := False;
            for j := 0 to High(fields) do
            begin
              len := fields[j].L;
              if len = 65535 then
              begin
                // IPFIX độ dài biến đổi
                if p >= setEnd then
                begin
                  cut := True;
                  Break;
                end;
                len := U8(Pkt, p);
                Inc(p);
                if len = 255 then
                begin
                  if p + 2 > setEnd then   // không đọc quá cuối gói
                  begin
                    cut := True;
                    Break;
                  end;
                  len := U16(Pkt, p);
                  Inc(p, 2);
                end;
              end;
              if p + len > setEnd then
              begin
                cut := True;
                Break;
              end;
              case fields[j].T of
                1, 85, 23: if rec.Bytes = 0 then rec.Bytes := UN(Pkt, p, len);
                2, 86, 24: if rec.Pkts = 0 then rec.Pkts := UN(Pkt, p, len);
                4: rec.Proto := UN(Pkt, p, len);
                7: rec.SPort := UN(Pkt, p, len);
                11: rec.DPort := UN(Pkt, p, len);
                8: if len = 4 then rec.Src := TIPv4(U32(Pkt, p));
                12: if len = 4 then rec.Dst := TIPv4(U32(Pkt, p));
                34, 305: sampling := EnsureRange(UN(Pkt, p, len), 1, 1000000);
              end;
              Inc(p, len);
            end;
            // bản ghi cụt (gói hỏng / giả): bỏ, không đọc tiếp từ giữa bản ghi
            if cut then
              Break;
            rec.Bytes := rec.Bytes * sampling;
            rec.Pkts := rec.Pkts * sampling;
            if (rec.Src <> 0) or (rec.Dst <> 0) then
            begin
              SetLength(r, Length(r) + 1);
              r[High(r)] := rec;
            end;
            Inc(n);
            // phần đệm cuối set (< 4 byte) – dừng
            if (recLen > 0) and (setEnd - p < recLen) then
              Break;
          end;
        end;
      end;
      off := setEnd;
    end;
    for j := 0 to High(FExp) do
      if FExp[j].Ip = From then
        Inc(FExp[j].Records, Length(r));
    AddRecs(r);
  finally
    FCs.Leave;
  end;
end;

{ sFlow v5: mẫu gói Ethernet → IPv4 }
procedure TFlowCollector.HandleSf(const Pkt: RawByteString; From: TIPv4);
var
  off, ns, i, fmt, slen, sEnd, rate, nr, k, rfmt, rlen, rEnd, frameLen, h, eth, ihl: Integer;
  r: TFlowRecs;
  rec: TFlowRec;
begin
  if (Length(Pkt) < 28) or (U32(Pkt, 0) <> 5) then
    Exit;
  off := 4;
  if U32(Pkt, off) = 2 then
    off := off + 4 + 16
  else
    off := off + 4 + 4;
  off := off + 12;   // sub agent · seq · uptime
  if off + 4 > Length(Pkt) then
    Exit;
  ns := U32(Pkt, off);
  Inc(off, 4);
  r := nil;
  for i := 1 to Min(ns, 64) do
  begin
    if off + 8 > Length(Pkt) then
      Break;
    fmt := U32(Pkt, off) and $FFF;
    // độ dài 32 bit không dấu từ gói: kiểm tra bằng Int64 – gán thẳng vào Integer thành số âm, đọc ngoài gói
    if U32(Pkt, off + 4) > Length(Pkt) then
      Break;
    slen := U32(Pkt, off + 4);
    Inc(off, 8);
    sEnd := off + slen;
    if sEnd > Length(Pkt) then
      Break;
    if (fmt = 1) or (fmt = 3) then
    begin
      if fmt = 1 then
        k := off + 32
      else
        k := off + 44;
      if k > sEnd then
        Break;
      if fmt = 1 then
        rate := Min(U32(Pkt, off + 8), 1000000)
      else
        rate := Min(U32(Pkt, off + 12), 1000000);
      nr := Min(U32(Pkt, k - 4), 1000);
      if rate < 1 then
        rate := 1;
      while (nr > 0) and (k + 8 <= sEnd) do
      begin
        Dec(nr);
        rfmt := U32(Pkt, k) and $FFF;
        if U32(Pkt, k + 4) > sEnd then
          Break;
        rlen := U32(Pkt, k + 4);
        Inc(k, 8);
        rEnd := k + rlen;
        if rEnd > sEnd then
          Break;
        // raw packet header, Ethernet: đủ 16 byte đầu bản ghi + 14 byte Ethernet mới đọc
        if (rfmt = 1) and (k + 30 <= rEnd) and (U32(Pkt, k) = 1) then
        begin
          frameLen := Min(U32(Pkt, k + 4), 65535);
          h := k + 16;
          eth := U16(Pkt, h + 12);
          Inc(h, 14);
          if eth = $8100 then
          begin
            if h + 4 > rEnd then
            begin
              k := rEnd;
              Continue;
            end;
            eth := U16(Pkt, h + 2);
            Inc(h, 4);
          end;
          if (eth = $0800) and (h + 20 <= rEnd) then
          begin
            rec := Default(TFlowRec);
            ihl := (U8(Pkt, h) and $F) * 4;
            rec.Proto := U8(Pkt, h + 9);
            rec.Src := TIPv4(U32(Pkt, h + 12));
            rec.Dst := TIPv4(U32(Pkt, h + 16));
            if ((rec.Proto = 6) or (rec.Proto = 17)) and (h + ihl + 4 <= rEnd) then
            begin
              rec.SPort := U16(Pkt, h + ihl);
              rec.DPort := U16(Pkt, h + ihl + 2);
            end;
            rec.Bytes := Int64(frameLen) * rate;
            rec.Pkts := rate;
            SetLength(r, Length(r) + 1);
            r[High(r)] := rec;
          end;
        end;
        k := rEnd;
      end;
    end;
    off := sEnd;
  end;
  FCs.Enter;
  try
    if not ExporterOk(From, 'sFlow', Length(r)) then  {noi18n}
    begin
      Inc(FDropped);
      Exit;
    end;
    AddRecs(r);
  finally
    FCs.Leave;
  end;
end;

procedure TFlowCollector.Feed(const Pkt: RawByteString; From: TIPv4; SFlow: Boolean);
begin
  if SFlow then
    HandleSf(Pkt, From)
  else
    HandleNf(Pkt, From);
end;

procedure TFlowCollector.Execute;
var
  pkt: RawByteString;
  ip: TIPv4;
  port: Word;
  k: Integer;
begin
  while not Terminated do
  begin
    if (FNf = BAD_SOCK) and (FSf = BAD_SOCK) then
    begin
      Sleep(200);
      Continue;
    end;
    try
      for k := 1 to 500 do
      begin
        if FNf = BAD_SOCK then
          Break;
        pkt := UdpRecvFrom(FNf, IfThen(k = 1, 20, 0), ip, port);
        if pkt = '' then
          Break;
        HandleNf(pkt, ip);
      end;
      for k := 1 to 500 do
      begin
        if FSf = BAD_SOCK then
          Break;
        pkt := UdpRecvFrom(FSf, IfThen(k = 1, 20, 0), ip, port);
        if pkt = '' then
          Break;
        HandleSf(pkt, ip);
      end;
      FCs.Enter;
      try
        ShiftMinutes;
        if HourOf(Now) <> FHour then
          FlushHour;
      finally
        FCs.Leave;
      end;
    except
      Sleep(50);
    end;
  end;
  FCs.Enter;
  try
    if FKeep then
    begin
      FHour := -1;
      FlushHour;
    end;
  finally
    FCs.Leave;
  end;
end;

function TFlowCollector.Snapshot: TFlowSnapshot;
var
  i: Integer;
begin
  FCs.Enter;
  try
    ShiftMinutes;
    Result := Default(TFlowSnapshot);
    Result.Since := FSince;
    Result.Listening := FListen;
    Result.Errors := FErrors;
    Result.TotalBytes := FTotalB;
    Result.TotalPkts := FTotalP;
    for i := 0 to 59 do
      Result.Minutes[i] := FMin[i];
    Result.Src := FSrc.Top(FLOW_TOP);
    Result.Dst := FDst.Top(FLOW_TOP);
    Result.Conv := FConv.Top(FLOW_TOP);
    Result.Apps := FApps.Top(FLOW_TOP);
    Result.Exporters := Copy(FExp);
    Result.Dropped := FDropped;
    Result.NoTemplate := FNoTpl;
  finally
    FCs.Leave;
  end;
end;

procedure TFlowCollector.Reset;
begin
  FCs.Enter;
  try
    FSrc.Clear;
    FDst.Clear;
    FConv.Clear;
    FApps.Clear;
    FillChar(FMin, SizeOf(FMin), 0);
    FTotalB := 0;
    FTotalP := 0;
    FDropped := 0;
    FNoTpl := 0;
    FSince := Now;
  finally
    FCs.Leave;
  end;
end;

{ ---------------------------------------------------------------- văn bản / JSON }

function FlowText(const S: TFlowSnapshot; TopN: Integer): string;
var
  sl: TStringList;

  procedure Sect(const Title: string; const T: TFlowTops);
  var
    i: Integer;
  begin
    sl.Add(Title);
    if Length(T) = 0 then
      sl.Add('  –');
    for i := 0 to Min(High(T), TopN - 1) do
      sl.Add(Format('  %-36s %10s  %5.1f%%', [T[i].Key, FlowBytesText(T[i].Bytes),  {noi18n}
        IfThen(S.TotalBytes > 0, 100 * T[i].Bytes / S.TotalBytes, 0)]));
    sl.Add('');
  end;

var
  i: Integer;
begin
  sl := TStringList.Create;
  try
    sl.Add(Format(_('Lưu lượng từ %s: %s · %d gói'), [FormatDateTime('dd"/"mm hh:nn', S.Since), FlowBytesText(S.TotalBytes),  {noi18n}
      S.TotalPkts]));
    if S.Listening <> '' then
      sl.Add(_('Đang nghe: ') + S.Listening);
    if S.Errors <> '' then
      sl.Add(_('Lỗi: ') + S.Errors);
    sl.Add(_('Thiết bị gửi:'));
    if Length(S.Exporters) = 0 then
      sl.Add('  ' + _('(chưa có – cấu hình router / switch gửi NetFlow / IPFIX / sFlow về máy này)'));
    for i := 0 to High(S.Exporters) do
      sl.Add(Format('  %-16s %-11s %8d gói  %s%s', [IpToStr(S.Exporters[i].Ip), S.Exporters[i].Kind, S.Exporters[i].Packets,  {noi18n}
        FormatDateTime('hh:nn:ss', S.Exporters[i].Last), IfThen(S.Exporters[i].Accepted, '', '  ' + _('(bỏ qua – nhiều thiết bị gửi là Pro)'))]));  {noi18n}
    if S.NoTemplate > 0 then
      sl.Add(Format(_('%d nhóm dữ liệu chờ template (NetFlow v9 / IPFIX gửi template định kỳ – đợi vài phút).'), [S.NoTemplate]));
    sl.Add('');
    Sect(_('Máy gửi nhiều nhất (nguồn):'), S.Src);
    Sect(_('Máy nhận nhiều nhất (đích):'), S.Dst);
    Sect(_('Cặp trao đổi nhiều nhất:'), S.Conv);
    Sect(_('Ứng dụng (giao thức / cổng):'), S.Apps);
    Result := sl.Text;
  finally
    sl.Free;
  end;
end;

function FlowJson(const S: TFlowSnapshot): string;
var
  o, e: TJSONObject;
  a: TJSONArray;
  i: Integer;
begin
  o := TJSONObject.Create;
  try
    o.Add('since', DateToISO8601(S.Since, False));  {noi18n}
    o.Add('listening', S.Listening);  {noi18n}
    o.Add('errors', S.Errors);  {noi18n}
    o.Add('bytes', S.TotalBytes);  {noi18n}
    o.Add('pkts', S.TotalPkts);  {noi18n}
    a := TJSONArray.Create;
    for i := 0 to 59 do
      a.Add(S.Minutes[i]);
    o.Add('minutes', a);  {noi18n}
    a := TJSONArray.Create;
    for i := 0 to High(S.Exporters) do
    begin
      e := TJSONObject.Create;
      e.Add('ip', IpToStr(S.Exporters[i].Ip));  {noi18n}
      e.Add('kind', S.Exporters[i].Kind);  {noi18n}
      e.Add('packets', S.Exporters[i].Packets);  {noi18n}
      e.Add('records', S.Exporters[i].Records);  {noi18n}
      e.Add('accepted', S.Exporters[i].Accepted);  {noi18n}
      a.Add(e);
    end;
    o.Add('exporters', a);  {noi18n}
    o.Add('src', TopsJson(S.Src));  {noi18n}
    o.Add('dst', TopsJson(S.Dst));  {noi18n}
    o.Add('conv', TopsJson(S.Conv));  {noi18n}
    o.Add('apps', TopsJson(S.Apps));  {noi18n}
    Result := o.FormatJSON;
  finally
    o.Free;
  end;
end;

function DemoFlow: TFlowSnapshot;

  procedure T(var A: TFlowTops; const K: string; MB: Double);
  begin
    SetLength(A, Length(A) + 1);
    A[High(A)].Key := K;
    A[High(A)].Bytes := Round(MB * 1e6);
    A[High(A)].Pkts := Round(MB * 1e6 / 900);
  end;

var
  i: Integer;
begin
  Result := Default(TFlowSnapshot);
  Result.Since := IncMinute(Now, -58);
  Result.Listening := 'NetFlow / IPFIX UDP 2055 · sFlow UDP 6343';  {noi18n}
  for i := 0 to 59 do
    Result.Minutes[i] := Round((40 + 25 * Sin(i / 6) + (i * 37 mod 17)) * 1e6 * IfThen((i > 30) and (i < 36), 3, 1));
  for i := 0 to 59 do
    Inc(Result.TotalBytes, Result.Minutes[i]);
  Result.TotalPkts := Result.TotalBytes div 900;
  SetLength(Result.Exporters, 1);
  StrToIp('192.168.1.1', Result.Exporters[0].Ip);  {noi18n}
  Result.Exporters[0].Kind := 'NetFlow v9';  {noi18n}
  Result.Exporters[0].Packets := 4120;
  Result.Exporters[0].Records := 61800;
  Result.Exporters[0].Last := Now;
  Result.Exporters[0].Accepted := True;
  T(Result.Src, '192.168.1.60', 820);  {noi18n}
  T(Result.Src, '203.0.113.10', 640);  {noi18n}
  T(Result.Src, '192.168.1.10', 410);  {noi18n}
  T(Result.Src, '192.168.1.32', 230);  {noi18n}
  T(Result.Src, '192.168.1.120', 96);  {noi18n}
  T(Result.Dst, '203.0.113.10', 790);  {noi18n}
  T(Result.Dst, '192.168.1.60', 650);  {noi18n}
  T(Result.Dst, '198.51.100.7', 300);  {noi18n}
  T(Result.Dst, '192.168.1.10', 260);  {noi18n}
  T(Result.Dst, '192.168.1.40', 120);  {noi18n}
  T(Result.Conv, '192.168.1.60 ↔ 203.0.113.10', 1380);  {noi18n}
  T(Result.Conv, '192.168.1.10 ↔ 198.51.100.7', 520);  {noi18n}
  T(Result.Conv, '192.168.1.32 ↔ 192.168.1.10', 240);  {noi18n}
  T(Result.Conv, '192.168.1.40 ↔ 192.168.1.20', 110);  {noi18n}
  T(Result.Apps, 'TCP/443', 1650);  {noi18n}
  T(Result.Apps, 'UDP/443', 420);  {noi18n}
  T(Result.Apps, 'TCP/445', 240);  {noi18n}
  T(Result.Apps, 'UDP/3478', 130);  {noi18n}
  T(Result.Apps, 'TCP/3389', 60);  {noi18n}
end;

function BuildNf5(const R: TFlowRecs): RawByteString;
var
  i: Integer;
  t: Int64;
begin
  t := DateTimeToUnix(Now);
  Result := W16(5) + W16(Length(R)) + W32(1000) + W32(t) + W32(0) + W32(1) + #0#0 + W16(0);
  for i := 0 to High(R) do
    Result := Result + W32(R[i].Src) + W32(R[i].Dst) + W32(0) + W16(1) + W16(2) + W32(R[i].Pkts) + W32(R[i].Bytes) +
      W32(0) + W32(0) + W16(R[i].SPort) + W16(R[i].DPort) + #0#0 + Chr(R[i].Proto) + #0 + W16(0) + W16(0) + #24#24 + #0#0;
end;

function FlowHistoryText(Day: TDateTime): string;
var
  fn: string;
  sl, outp: TStringList;
  i, j: Integer;
  d: TJSONData;
  a: TJSONArray;
begin
  fn := IncludeTrailingPathDelimiter(DataDir) + 'flows' + PathDelim + 'flow-' + FormatDateTime('yyyy"-"mm"-"dd', Day) + '.jsonl';  {noi18n}
  if not FileExists(fn) then
    Exit(_('Chưa có số liệu lưu cho ngày này.'));
  sl := TStringList.Create;
  outp := TStringList.Create;
  try
    sl.LoadFromFile(fn);
    for i := 0 to sl.Count - 1 do
    begin
      d := nil;
      try
        d := GetJSON(sl[i]);
        if d is TJSONObject then
        begin
          outp.Add(Copy(TJSONObject(d).Get('hour', ''), 12, 5) + '  ' + FlowBytesText(TJSONObject(d).Get('bytes', Int64(0))));  {noi18n}
          if TJSONObject(d).Find('src', a) then  {noi18n}
            for j := 0 to Min(a.Count, 3) - 1 do
              outp.Add('    ' + a.Objects[j].Get('key', '') + '  ' + FlowBytesText(a.Objects[j].Get('bytes', Int64(0))));  {noi18n}
        end;
      except
      end;
      d.Free;
    end;
    Result := outp.Text;
  finally
    outp.Free;
    sl.Free;
  end;
end;

end.
