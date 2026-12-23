// Lazarus
unit unit1;

{$mode objfpc}{$H+}

interface

uses
  Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms, Dialogs,
  ExtCtrls, StdCtrls, IniFiles, Registry, Menus;

type
  TMemoryStatusEx = packed record
    dwLength: DWORD;
    ulMemoryLoad: DWORD;
    ullTotalPhys: Int64;
    ullAvailPhys: Int64;
    ullTotalPageFile: Int64;
    ullAvailPageFile: Int64;
    ullTotalVirtual: Int64;
    ullAvailVirtual: Int64;
    ullAvailExtendedVirtual: Int64;
  end;

  TProcMemCounters = packed record
    cb: DWORD;
    PageFaultCount: DWORD;
    PeakWorkingSetSize: NativeInt;
    WorkingSetSize: NativeInt;
    QuotaPeakPagedPoolUsage: NativeInt;
    QuotaPagedPoolUsage: NativeInt;
    QuotaPeakNonPagedPoolUsage: NativeInt;
    QuotaNonPagedPoolUsage: NativeInt;
    PagefileUsage: NativeInt;
    PeakPagefileUsage: NativeInt;
  end;

function GlobalMemoryStatusEx(var lpMemoryStatus: TMemoryStatusEx): BOOL; stdcall;
  external 'kernel32' name 'GlobalMemoryStatusEx';

function GetProcessMemoryInfo(Process: THandle;
  var ppProcessMemoryCounters: TProcMemCounters; cb: DWORD): BOOL; stdcall;
  external 'psapi' name 'GetProcessMemoryInfo';

const
  WM_TRAYMSG = WM_USER + 1;
  NIM_ADD = $00000000;
  NIM_MODIFY = $00000001;
  NIM_DELETE = $00000002;
  NIF_MESSAGE = $00000001;
  NIF_ICON = $00000002;
  NIF_TIP = $00000004;

type
  TNotifyIconDataX = packed record
    cbSize: DWORD;
    Wnd: HWND;
    uID: UINT;
    uFlags: UINT;
    uCallbackMessage: UINT;
    hIcon: HICON;
    szTip: array[0..127] of WideChar;
    State: DWORD;
    StateFlags: DWORD;
    Guid: array[0..15] of Byte;
    TaskBarCreated: ULONGLONG;
  end;

function Shell_NotifyIconW(dwMessage: DWORD; lpData: Pointer): BOOL; stdcall;
  external 'shell32' name 'Shell_NotifyIconW';

type

  { TForm1 }

  TForm1 = class(TForm)
    PanelInfo: TPanel;
    lblHeadSys: TLabel;
    lblComputer: TLabel;
    lblUser: TLabel;
    lblOS: TLabel;
    lblCpu: TLabel;
    lblHeadMem: TLabel;
    lblMemTotal: TLabel;
    lblMemFree: TLabel;
    lblMemLoad: TLabel;
    lblAppMem: TLabel;
    lblHeadCfg: TLabel;
    lblCfgPath: TLabel;
    PanelLog: TPanel;
    lblLogHead: TLabel;
    Memo1: TMemo;
    Timer1: TTimer;
    TimerInfo: TTimer;
    TimerTest: TTimer;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure Timer1Timer(Sender: TObject);
    procedure TimerInfoTimer(Sender: TObject);
    procedure TimerTestTimer(Sender: TObject);
  private
    hCom: THandle;
    LastState: Word;
    ConfigFile, LogFileName: string;
    PortName, WinTitle, WinClass: string;
    BaudRate: DWORD;
    SlaveID: Byte;
    RegAddr, TriggerValue, ResetValue, PollInterval, ActivateDelay, KeyDelay, MaxLogLines: Word;
    TestRunOnStart: Boolean;
    RunEverySec: Word;
    AllowClose: Boolean;
    TrayData: TNotifyIconDataX;
    TrayMenu: TPopupMenu;
    KeyList: TList;
    procedure LoadConfig;
    procedure Log(const Msg: string);
    procedure UpdateSysInfo;
    procedure UpdateMemInfo;
    procedure CreateTray;
    procedure RemoveTray;
    procedure TrayMsg(var Message: TMessage); message WM_TRAYMSG;
    procedure TrayShowClick(Sender: TObject);
    procedure TrayExitClick(Sender: TObject);
    procedure FormMinimize(Sender: TObject);
    procedure WMSize(var Message: TMessage); message WM_SIZE;
    procedure FormClose(Sender: TObject; var ACloseAction: TCloseAction);
    function OpenComPort(const APortName: string): Boolean;
    function ReadModbusRegister(ASlaveID: Byte; ARegAddr: Word; var Value: Word): Boolean;
    function WriteModbusRegister(ASlaveID: Byte; ARegAddr: Word; AValue: Word): Boolean;
    procedure PressKey(VK: Byte; hTarget: HWND);
    procedure ExecuteSequence;
  end;

var
  Form1: TForm1;

implementation

{$R *.lfm}

// Расчет контрольной суммы Modbus CRC-16
function CalcCRC16(const Data: array of Byte; Len: Integer): Word;
var
  i, j: Integer;
  crc: Word;
begin
  crc := $FFFF;
  for i := 0 to Len - 1 do
  begin
    crc := crc xor Data[i];
    for j := 0 to 7 do
    begin
      if (crc and 1) <> 0 then
        crc := (crc shr 1) xor $A001
      else
        crc := crc shr 1;
    end;
  end;
  Result := crc;
end;

function FmtMB(const Bytes: Int64): string;
begin
  Result := FormatFloat('0.0', Bytes / (1024 * 1024)) + ' МБ';
end;

// Разбор имени клавиши из config.ini: 'A', '1', 'SPACE', 'ENTER', 'F5', '$41'
function ParseKeyToken(const Token: string): Byte;
var
  s: string;
  n: Integer;
begin
  Result := 0;
  s := UpperCase(Trim(Token));
  if s = '' then Exit;
  if Length(s) = 1 then Exit(Byte(Ord(s[1])));
  if s = 'SPACE' then Exit($20);
  if s = 'ENTER' then Exit($0D);
  if s = 'TAB' then Exit($09);
  if s = 'ESC' then Exit($1B);
  if s = 'BACK' then Exit($08);
  if (s[1] = 'F') and (Length(s) > 1) then
  begin
    n := StrToIntDef(Copy(s, 2, Length(s) - 1), 0);
    if (n >= 1) and (n <= 12) then Exit($70 + n - 1);
  end;
  n := StrToIntDef(s, -1);
  if (n >= 0) and (n <= 255) then Exit(Byte(n));
end;

function KeyName(VK: Byte): string;
begin
  case VK of
    $08: Result := 'BACK';
    $09: Result := 'TAB';
    $0D: Result := 'ENTER';
    $1B: Result := 'ESC';
    $20: Result := 'SPACE';
    $70..$7B: Result := 'F' + IntToStr(VK - $70 + 1);
  else
    if (VK >= Ord('A')) and (VK <= Ord('Z')) then Result := Chr(VK)
    else if (VK >= Ord('0')) and (VK <= Ord('9')) then Result := Chr(VK)
    else Result := '$' + IntToHex(VK, 2);
  end;
end;

// Открытие COM-порта (например, '\\.\COM3')
function TForm1.OpenComPort(const APortName: string): Boolean;
var
  dcb: TDCB;
  timeouts: TCommTimeouts;
begin
  Result := False;
  hCom := CreateFile(PChar(APortName), GENERIC_READ or GENERIC_WRITE, 0, nil,
    OPEN_EXISTING, 0, 0);
  if hCom = INVALID_HANDLE_VALUE then Exit;

  FillChar(dcb, SizeOf(dcb), 0);
  GetCommState(hCom, dcb);
  dcb.BaudRate := BaudRate;
  dcb.ByteSize := 8;
  dcb.Parity := NOPARITY;
  dcb.StopBits := ONESTOPBIT;
  SetCommState(hCom, dcb);

  timeouts.ReadIntervalTimeout := 50;
  timeouts.ReadTotalTimeoutConstant := 100;
  timeouts.ReadTotalTimeoutMultiplier := 10;
  timeouts.WriteTotalTimeoutConstant := 100;
  timeouts.WriteTotalTimeoutMultiplier := 10;
  SetCommTimeouts(hCom, timeouts);

  Result := True;
end;

// Чтение одного регистра (функция 0x03) из ПР102
function TForm1.ReadModbusRegister(ASlaveID: Byte; ARegAddr: Word; var Value: Word): Boolean;
var
  Req: array[0..7] of Byte;
  Resp: array[0..6] of Byte;
  crc: Word;
  Written, BytesRead: DWORD;
begin
  Result := False;
  if hCom = INVALID_HANDLE_VALUE then Exit;

  FillChar(Req, SizeOf(Req), 0);
  FillChar(Resp, SizeOf(Resp), 0);
  Written := 0;
  BytesRead := 0;
  Req[0] := ASlaveID;
  Req[1] := $03; // Чтение Holding Registers
  Req[2] := Hi(ARegAddr);
  Req[3] := Lo(ARegAddr);
  Req[4] := $00;
  Req[5] := $01; // Читаем 1 регистр
  crc := CalcCRC16(Req, 6);
  Req[6] := Lo(crc);
  Req[7] := Hi(crc);

  PurgeComm(hCom, PURGE_RXCLEAR or PURGE_TXCLEAR);
  WriteFile(hCom, Req, 8, Written, nil);

  if ReadFile(hCom, Resp, 7, BytesRead, nil) and (BytesRead = 7) then
  begin
    if (Resp[0] = ASlaveID) and (Resp[1] = $03) then
    begin
      Value := (Word(Resp[3]) shl 8) or Resp[4];
      Result := True;
    end;
  end;
end;

// Запись одного регистра (функция 0x06) — сброс триггера после нажатий
function TForm1.WriteModbusRegister(ASlaveID: Byte; ARegAddr: Word; AValue: Word): Boolean;
var
  Req: array[0..7] of Byte;
  Resp: array[0..7] of Byte;
  crc: Word;
  Written, BytesRead: DWORD;
begin
  Result := False;
  if hCom = INVALID_HANDLE_VALUE then Exit;

  FillChar(Req, SizeOf(Req), 0);
  FillChar(Resp, SizeOf(Resp), 0);
  Written := 0;
  BytesRead := 0;
  Req[0] := ASlaveID;
  Req[1] := $06; // Запись Holding Register
  Req[2] := Hi(ARegAddr);
  Req[3] := Lo(ARegAddr);
  Req[4] := Hi(AValue);
  Req[5] := Lo(AValue);
  crc := CalcCRC16(Req, 6);
  Req[6] := Lo(crc);
  Req[7] := Hi(crc);

  PurgeComm(hCom, PURGE_RXCLEAR or PURGE_TXCLEAR);
  WriteFile(hCom, Req, 8, Written, nil);

  if ReadFile(hCom, Resp, 8, BytesRead, nil) and (BytesRead = 8) then
    Result := (Resp[0] = ASlaveID) and (Resp[1] = $06);
end;

// Нажатие клавиши: PostMessage в целевое окно (без фокуса), иначе keybd_event
procedure TForm1.PressKey(VK: Byte; hTarget: HWND);
var
  ScanCode: Byte;
begin
  ScanCode := MapVirtualKey(VK, 0);
  if hTarget <> 0 then
  begin
    PostMessage(hTarget, WM_KEYDOWN, VK, ScanCode);
    PostMessage(hTarget, WM_CHAR, VK, 0);
    Sleep(50);
    PostMessage(hTarget, WM_KEYUP, VK, LongWord(ScanCode) or $80000000);
  end
  else
  begin
    keybd_event(VK, ScanCode, 0, 0);
    Sleep(50);
    keybd_event(VK, ScanCode, KEYEVENTF_KEYUP, 0);
  end;
end;

// Лог с указанием времени: в memo (чч:мм:сс) и в файл (ДД.ММ.ГГГД чч:мм:сс)
procedure TForm1.Log(const Msg: string);
var
  S: RawByteString;
  hLog: THandle;
  w: DWORD;
begin
  try
    Memo1.Lines.Add(FormatDateTime('hh:nn:ss', Now) + '  ' + Msg);
    if (MaxLogLines > 0) and (Memo1.Lines.Count > MaxLogLines) then
      Memo1.Lines.Delete(0);
    if Memo1.HandleAllocated then
      Memo1.SelStart := Length(Memo1.Lines.Text);
  except
    // memo ещё не готова — пишем только в файл
  end;

  if LogFileName <> '' then
  begin
    try
      S := UTF8Encode(FormatDateTime('dd.mm.yyyy hh:nn:ss', Now) + '  ' + Msg + sLineBreak);
      // OPEN_ALWAYS: дока без CREATE_ALWAYS (CREATE_ALWAYS обрезает файл)
      hLog := CreateFile(PChar(LogFileName), GENERIC_WRITE, 0, nil, OPEN_ALWAYS, FILE_ATTRIBUTE_NORMAL, 0);
      if hLog <> INVALID_HANDLE_VALUE then
      begin
        SetFilePointer(hLog, 0, nil, FILE_END);
        WriteFile(hLog, S[1], Length(S), w, nil);
        CloseHandle(hLog);
      end;
    except
      // не плодим рекурсию логирования
    end;
  end;
end;

// Загрузка параметров из config.ini
procedure TForm1.CreateTray;
var
  mi: TMenuItem;
  sTip: string;
  i: Integer;
begin
  TrayMenu := TPopupMenu.Create(Self);
  TrayMenu.Name := 'TrayMenu';

  mi := TMenuItem.Create(TrayMenu);
  mi.Caption := 'Показать окно';
  mi.OnClick := @TrayShowClick;
  TrayMenu.Items.Add(mi);

  mi := TMenuItem.Create(TrayMenu);
  mi.Caption := 'Выход';
  mi.OnClick := @TrayExitClick;
  TrayMenu.Items.Add(mi);

  FillChar(TrayData, SizeOf(TrayData), 0);
  TrayData.cbSize := SizeOf(TrayData);
  TrayData.Wnd := Self.Handle;
  TrayData.uID := 1;
  TrayData.uFlags := NIF_MESSAGE or NIF_ICON or NIF_TIP;
  TrayData.uCallbackMessage := WM_TRAYMSG;
  TrayData.hIcon := Application.Icon.Handle;
  if TrayData.hIcon = 0 then
    TrayData.hIcon := LoadIcon(0, IDI_APPLICATION);
  sTip := 'AutoErrosia — правый клик: меню';
  for i := 0 to Length(sTip) - 1 do
    TrayData.szTip[i] := WideChar(sTip[i]);
  TrayData.szTip[Length(sTip)] := #0;
  Shell_NotifyIconW(NIM_ADD, @TrayData);
end;

procedure TForm1.RemoveTray;
begin
  Shell_NotifyIconW(NIM_DELETE, @TrayData);
end;

procedure TForm1.TrayMsg(var Message: TMessage);
var
  pt: TPoint;
begin
  case Message.LParam of
    WM_LBUTTONDBLCLK, WM_LBUTTONUP:
    begin
      ShowWindow(Handle, SW_RESTORE);
      ShowWindow(Handle, SW_SHOW);
      SetForegroundWindow(Handle);
    end;
    WM_RBUTTONUP:
    begin
      GetCursorPos(pt);
      TrayMenu.Popup(pt.X, pt.Y);
    end;
  end;
end;

procedure TForm1.TrayShowClick(Sender: TObject);
begin
  ShowWindow(Handle, SW_RESTORE);
  ShowWindow(Handle, SW_SHOW);
  SetForegroundWindow(Handle);
end;

procedure TForm1.TrayExitClick(Sender: TObject);
begin
  AllowClose := True;
  Close;
end;

procedure TForm1.FormMinimize(Sender: TObject);
begin
  ShowWindow(Handle, SW_HIDE);
end;

procedure TForm1.WMSize(var Message: TMessage);
begin
  inherited;
  if Message.WParam = SIZE_MINIMIZED then
  begin
    ShowWindow(Handle, SW_HIDE); // сворачиваем в трей
    Log('Окно свёрнуто в трей');
  end;
end;

procedure TForm1.FormClose(Sender: TObject; var ACloseAction: TCloseAction);
begin
  if not AllowClose then
    ACloseAction := caMinimize; // закрытие окна = сворачивание в трей
end;

// Загрузка параметров из config.ini
procedure TForm1.LoadConfig;
var
  ini: TIniFile;
  tokens: TStringList;
  i, code: Integer;
begin
  ConfigFile := ExtractFilePath(ParamStr(0)) + 'config.ini';
  KeyList.Clear;
  ini := TIniFile.Create(ConfigFile);
  try
    PortName := ini.ReadString('Serial', 'Port', '\\.\COM3');
    BaudRate := ini.ReadInteger('Serial', 'Baud', 9600);
    SlaveID := ini.ReadInteger('Serial', 'SlaveID', 16);
    RegAddr := ini.ReadInteger('Serial', 'Register', 512);
    TriggerValue := ini.ReadInteger('Serial', 'TriggerValue', 1);
    ResetValue := ini.ReadInteger('Serial', 'ResetValue', 0);
    PollInterval := ini.ReadInteger('Serial', 'PollInterval', 200);

    WinTitle := ini.ReadString('Window', 'Title', 'Заголовок окна программы');
    WinClass := ini.ReadString('Window', 'Class', '');

    tokens := TStringList.Create;
    try
      tokens.Delimiter := ',';
      tokens.DelimitedText := ini.ReadString('Keys', 'Keys', '1,2,3');
      for i := 0 to tokens.Count - 1 do
      begin
        code := ParseKeyToken(tokens[i]);
        if code <> 0 then
          KeyList.Add(Pointer(NativeInt(code)))
        else
          Log('Неизвестная клавиша "' + tokens[i] + '" в config.ini');
      end;
    finally
      tokens.Free;
    end;

    ActivateDelay := ini.ReadInteger('Keys', 'ActivateDelay', 300);
    KeyDelay := ini.ReadInteger('Keys', 'KeyDelay', 500);

    LogFileName := ini.ReadString('Log', 'File', 'autoerrosia.log');
    if (LogFileName <> '') and (ExtractFilePath(LogFileName) = '') then
      LogFileName := ExtractFilePath(ParamStr(0)) + LogFileName;
    MaxLogLines := ini.ReadInteger('Log', 'MaxLines', 2000);
    TestRunOnStart := ini.ReadBool('Test', 'RunOnStart', False);
    RunEverySec := ini.ReadInteger('Test', 'RunEverySec', 0);
  finally
    ini.Free;
  end;
end;

procedure TForm1.UpdateSysInfo;
var
  R: TRegistry;
  parts: TStringList;
  osName: string;
  i: Integer;
  si: TSystemInfo;
begin
  osName := '';
  R := TRegistry.Create(KEY_READ);
  parts := TStringList.Create;
  try
    R.RootKey := HKEY_LOCAL_MACHINE;
    if R.OpenKey('SOFTWARE\Microsoft\Windows NT\CurrentVersion', False) then
    begin
      if R.ValueExists('ProductName') then parts.Add(R.ReadString('ProductName'));
      if R.ValueExists('DisplayVersion') and (R.ReadString('DisplayVersion') <> '') then
        parts.Add(R.ReadString('DisplayVersion'));
      if R.ValueExists('CurrentBuild') then
        parts.Add('build ' + R.ReadString('CurrentBuild'));
      R.CloseKey;
      for i := 0 to parts.Count - 1 do
        osName := osName + parts[i] + ' ';
      osName := Trim(osName);
    end;
  finally
    parts.Free;
    R.Free;
  end;
  if osName = '' then osName := 'Windows';
  FillChar(si, SizeOf(si), 0);
  GetSystemInfo(si);
  lblOS.Caption := 'ОС: ' + osName;
  lblCpu.Caption := 'CPU: ' + IntToStr(si.dwNumberOfProcessors) + ' процессоров';
  lblComputer.Caption := 'Компьютер: ' + GetEnvironmentVariable('COMPUTERNAME');
  lblUser.Caption := 'Пользователь: ' + GetEnvironmentVariable('USERNAME');
end;

procedure TForm1.UpdateMemInfo;
var
  m: TMemoryStatusEx;
  pm: TProcMemCounters;
begin
  m.dwLength := SizeOf(m);
  if GlobalMemoryStatusEx(m) then
  begin
    lblMemTotal.Caption := 'Всего RAM: ' + FmtMB(m.ullTotalPhys);
    lblMemFree.Caption := 'Свободно RAM: ' + FmtMB(m.ullAvailPhys);
    lblMemLoad.Caption := 'Загрузка RAM: ' + IntToStr(m.ulMemoryLoad) + ' %';
  end;
  pm.cb := SizeOf(pm);
  if GetProcessMemoryInfo(GetCurrentProcess, pm, SizeOf(pm)) then
    lblAppMem.Caption := 'Процесс (рабочий набор): ' + FmtMB(pm.WorkingSetSize);
end;

// Поиск окна и нажатие клавиш из конфигурации
procedure TForm1.ExecuteSequence;
var
  hTarget: HWND;
  i: Integer;
  VK: Byte;
begin
  if WinClass <> '' then
    hTarget := FindWindow(PChar(WinClass), PChar(WinTitle))
  else if WinTitle <> '' then
    hTarget := FindWindow(nil, PChar(WinTitle))
  else
    hTarget := 0;

  if hTarget = 0 then
  begin
    Log('Окно "' + WinTitle + '" не найдено!');
    Exit;
  end;

  Log('Окно найдено: "' + WinTitle + '", класс "' + WinClass + '"');
  SetForegroundWindow(hTarget);
  Sleep(ActivateDelay);

  for i := 0 to KeyList.Count - 1 do
  begin
    VK := Byte(PtrUInt(KeyList[i]));
    PressKey(VK, hTarget);
    Log('Нажата клавиша ' + KeyName(VK));
    if i < KeyList.Count - 1 then
      Sleep(KeyDelay);
  end;
end;

procedure TForm1.FormCreate(Sender: TObject);
begin
  KeyList := TList.Create;
  LastState := 0;
  hCom := INVALID_HANDLE_VALUE;
  MaxLogLines := 2000;
  AllowClose := False;

  OnClose := @FormClose;

  LoadConfig;
  CreateTray;
  lblCfgPath.Caption := 'Файл: ' + ConfigFile;
  UpdateSysInfo;
  UpdateMemInfo;

  Log('Запуск программы. Конфигурация: ' + ConfigFile);
  Log(lblOS.Caption + '; ' + lblCpu.Caption + '; ' + lblMemTotal.Caption +
    '; ' + lblMemFree.Caption + '; ' + lblMemLoad.Caption + '; ' + lblAppMem.Caption);
  if OpenComPort(PortName) then
    Log('Порт ' + PortName + ' открыт, ' + IntToStr(BaudRate) + ' бод')
  else
    Log('Ошибка открытия порта ' + PortName);

  Timer1.Interval := PollInterval; // Опрос Modbus
  Timer1.Enabled := True;
  TimerInfo.Interval := 1000;      // Обновление информации о памяти
  TimerInfo.Enabled := True;

  if TestRunOnStart then
  begin
    Log('Test RunOnStart: запуск последовательности вручную');
    ExecuteSequence;
  end;

  if RunEverySec > 0 then
  begin
    TimerTest.Interval := RunEverySec * 1000;
    TimerTest.Enabled := True;
    Log('Test RunEverySec: последовательность каждые ' + IntToStr(RunEverySec) + ' сек');
  end;
end;

procedure TForm1.TimerTestTimer(Sender: TObject);
begin
  ExecuteSequence;
end;

procedure TForm1.FormDestroy(Sender: TObject);
begin
  RemoveTray;
  if hCom <> INVALID_HANDLE_VALUE then
    CloseHandle(hCom);
  FreeAndNil(KeyList);
end;

procedure TForm1.TimerInfoTimer(Sender: TObject);
begin
  UpdateMemInfo;
end;

procedure TForm1.Timer1Timer(Sender: TObject);
var
  CurrentVal: Word;
begin
  CurrentVal := 0;
  if ReadModbusRegister(SlaveID, RegAddr, CurrentVal) then
  begin
    // Срабатываем только по фронту: было не TriggerValue, стало TriggerValue
    if (CurrentVal = TriggerValue) and (LastState <> TriggerValue) then
    begin
      Timer1.Enabled := False; // Останавливаем таймер на время нажатий
      try
        ExecuteSequence;
        if WriteModbusRegister(SlaveID, RegAddr, ResetValue) then
        begin
          LastState := ResetValue;
          Log('Регистр ' + IntToStr(RegAddr) + ' сброшен в ' + IntToStr(ResetValue));
        end
        else
        begin
          LastState := TriggerValue;
          Log('Не удалось сбросить регистр ' + IntToStr(RegAddr) +
            ' — следующее срабатывание только по новому фронту');
        end;
      finally
        Timer1.Enabled := True;
      end;
    end;
    LastState := CurrentVal;
  end;
end;

end.
