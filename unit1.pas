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
  RT_GROUP_ICON = PWideChar(10);
  LR_SHARED = 0;

type
  TNotifyIconDataX = packed record
    cbSize: DWORD;
    Wnd: HWND;
    uID: UINT;
    uFlags: UINT;
    uCallbackMessage: UINT;
    hIcon: HICON;
    szTip: array[0..63] of AnsiChar;
    State: DWORD;
    StateFlags: DWORD;
    SafeProcessBase: DWORD;
    NoRoamGate: DWORD;
    TiledName: array[0..259] of AnsiChar;
  end;

function Shell_NotifyIconA(dwMessage: DWORD; lpData: Pointer): BOOL; stdcall;
  external 'shell32' name 'Shell_NotifyIconA';

function LoadImageW(hinst: HINST; lptilename: PWideChar; lptype: PWideChar;
  cx, cy, fuLoad: UINT): HICON; stdcall; external 'user32' name 'LoadImageW';

type
  TSeqStep = record
    Title: string;
    Match: string;
    Pause: Integer;
    PostDelay: Integer;
    Keys: TList;
    LogState: Boolean;
    ClickOK: Boolean;
  end;
  TSeqStepPtr = ^TSeqStep;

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
    TriggerMask, ReadyBit: Word;
    TestRunOnStart: Boolean;
    RunEverySec: Word;
    AllowClose: Boolean;
    TrayData: TNotifyIconDataX;
    TrayMenu: TPopupMenu;
    KeyList: TList;
    SeqSteps: TList;
    ProcessedWins: TList;
    ScanTimer: TTimer;
    ScanInterval: Integer;
    ScanBusy: Boolean;
    hSmallIcon: HICON;
    procedure CenterOnPrimaryMonitor;
    procedure LoadConfig;
    procedure Log(const Msg: string);
    procedure SleepUI(Ms: Integer);
    procedure LogControlStates(hWin: HWND; const Title: string);
    procedure ProcessWindow(const Step: TSeqStep; hWin: HWND);
    procedure PurgeProcessed;
    procedure ScanPass;
    procedure TimerScanTimer(Sender: TObject);
    procedure ExecuteLegacy;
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

const
  BM_GETCHECK_MSG = $00F0;
  BM_CLICK_MSG = $00F5;
  BSC_GROUPBOX = $7;

var
  gSearchTitle: string;
  gSearchExact: Boolean;
  gFoundWin: HWND;

// Текст контрола (GetWindowText через SendMessageTimeout, не зависает при занятом GUI-потоке)
function ControlText(h: HWND): string;
var
  buf: array[0..255] of WideChar;
begin
  FillChar(buf, SizeOf(buf), 0);
  SendMessageTimeoutW(h, WM_GETTEXT, 255, LPARAM(@buf[0]), SMTO_ABORTIFHUNG, 300, nil);
  Result := buf;
end;

function ControlClass(h: HWND): string;
var
  buf: array[0..255] of WideChar;
begin
  FillChar(buf, SizeOf(buf), 0);
  GetClassNameW(h, buf, 256);
  Result := buf;
end;

function CollectChildCB(h: HWND; lparam: LPARAM): BOOL; stdcall;
begin
  TList(lparam).Add(Pointer(h));
  Result := True;
end;

function CollectChilds(hWin: HWND): TList;
begin
  Result := TList.Create;
  EnumChildWindows(hWin, @CollectChildCB, LPARAM(Result));
end;

function EnumTitleCB(h: HWND; lparam: LPARAM): BOOL; stdcall;
var
  t: string;
begin
  Result := True;
  if not IsWindowVisible(h) then
    Exit;
  t := ControlText(h);
  if gSearchExact then
  begin
    if t = gSearchTitle then
    begin
      gFoundWin := h;
      Result := False;
    end;
  end
  else if Pos(gSearchTitle, t) > 0 then
  begin
    gFoundWin := h;
    Result := False;
  end;
end;

// Поиск верхнеуровневого окна: exact = точный заголовок (FindWindow + обход),
// contains = заголовок содержит строку
function FindByTitle(const Title: string; Exact: Boolean): HWND;
begin
  Result := 0;
  if Exact then
  begin
    Result := FindWindow(nil, PChar(Title));
    if Result <> 0 then
      Exit;
  end;
  gSearchTitle := Title;
  gSearchExact := Exact;
  gFoundWin := 0;
  EnumWindows(@EnumTitleCB, 0);
  Result := gFoundWin;
end;

// Кнопка OK в окне: точная 'OK', затем containing 'OK', затем первая кнопка;
// groupbox (BSC_GROUPBOX) не считается кнопкой
function FindButtonOK(hWin: HWND): HWND;
var
  lst: TList;
  i: Integer;
  h: HWND;
  cap: string;
  best, cand, first: HWND;
begin
  Result := 0;
  lst := CollectChilds(hWin);
  try
    best := 0;
    cand := 0;
    first := 0;
    for i := 0 to lst.Count - 1 do
    begin
      h := HWND(lst[i]);
      if ControlClass(h) <> 'Button' then
        Continue;
      if ((GetWindowLong(h, GWL_STYLE) and $F) = BSC_GROUPBOX) then
        Continue;
      cap := UpperCase(ControlText(h));
      if first = 0 then
        first := h;
      if (best = 0) and (cap = 'OK') then
        best := h;
      if (cand = 0) and (Pos('OK', cap) > 0) then
        cand := h;
    end;
    if best <> 0 then
      Result := best
    else if cand <> 0 then
      Result := cand
    else
      Result := first;
  finally
    lst.Free;
  end;
end;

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

// Расшифровка регистра состояния: бит0 = вход 1, ..., бит ReadyBit = сигнал готовности
function BitsToString(Value: Word; ReadyBit: Integer): string;
var
  i: Integer;
begin
  Result := '';
  for i := 0 to 15 do
    if (Value and (1 shl i)) <> 0 then
    begin
      if Result <> '' then
        Result := Result + ', ';
      if i = ReadyBit then
        Result := Result + 'готовность'
      else
        Result := Result + 'вход ' + IntToStr(i + 1);
    end;
  if Result = '' then
    Result := '0 (входы не активны)';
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

// Список клавиш из строки '1,2,3,4' (парсинг как в ParseKeyToken)
function ParseKeyList(const S: string): TList;
var
  tokens: TStringList;
  i, code: Integer;
begin
  Result := TList.Create;
  tokens := TStringList.Create;
  try
    tokens.Delimiter := ',';
    tokens.DelimitedText := S;
    for i := 0 to tokens.Count - 1 do
    begin
      code := ParseKeyToken(tokens[i]);
      if code <> 0 then
        Result.Add(Pointer(NativeInt(code)));
    end;
  finally
    tokens.Free;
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
    if (Resp[0] = ASlaveID) and (Resp[1] = $03) and (Resp[2] = 2) then
    begin
      crc := CalcCRC16(Resp, 5);
      if (Resp[5] = Lo(crc)) and (Resp[6] = Hi(crc)) then
      begin
        Value := (Word(Resp[3]) shl 8) or Resp[4];
        Result := True;
      end;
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
  begin
    crc := CalcCRC16(Resp, 6);
    Result := (Resp[0] = ASlaveID) and (Resp[1] = $06)
      and (Resp[2] = Hi(ARegAddr)) and (Resp[3] = Lo(ARegAddr))
      and (Resp[4] = Hi(AValue)) and (Resp[5] = Lo(AValue))
      and (Resp[6] = Lo(crc)) and (Resp[7] = Hi(crc));
  end;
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

// Интервальная пауза с обработкой сообщений (UI не «зависает», лог обновляется)
procedure TForm1.SleepUI(Ms: Integer);
var
  t0: Int64;
begin
  t0 := Int64(GetTickCount64);
  while Int64(GetTickCount64) - t0 < Ms do
  begin
    Sleep(50);
    Application.ProcessMessages;
  end;
end;

// Лог состояния всех контролов окна: радиокнопки/чекбоксы [x]/[ ], поля Edit, метки
procedure TForm1.LogControlStates(hWin: HWND; const Title: string);
var
  lst: TList;
  i: Integer;
  h: HWND;
  cls, txt: string;
  st: NativeInt;
begin
  lst := CollectChilds(hWin);
  try
    Log('Состояние окна "' + Title + '" (' + IntToStr(lst.Count) + ' эл.):');
    for i := 0 to lst.Count - 1 do
    begin
      h := HWND(lst[i]);
      cls := ControlClass(h);
      txt := ControlText(h);
      if cls = 'Button' then
      begin
        if ((GetWindowLong(h, GWL_STYLE) and $F) = BSC_GROUPBOX) then
          Continue;
        st := NativeInt(SendMessageTimeoutW(h, BM_GETCHECK_MSG, 0, 0, SMTO_ABORTIFHUNG, 300, nil));
        if st = 1 then
          Log('  [x] ' + txt)
        else
          Log('  [ ] ' + txt);
      end
      else if cls = 'Edit' then
        Log('  поле: "' + txt + '"')
      else if cls = 'Static' then
        Log('  метка: "' + txt + '"');
    end;
  finally
    lst.Free;
  end;
end;

// Обработка найденного окна: лог состояний, пауза из ini, клавиши, клик OK (иначе ENTER)
procedure TForm1.ProcessWindow(const Step: TSeqStep; hWin: HWND);
var
  hOK: HWND;
  i: Integer;
  VK: Byte;
begin
  Log('Окно "' + Step.Title + '" найдено, класс "' + ControlClass(hWin) + '"');

  if Step.LogState then
    LogControlStates(hWin, Step.Title);

  if Step.Pause > 0 then
  begin
    Log('Пауза ' + IntToStr(Step.Pause) + ' мс перед нажатием (' + Step.Title + ')');
    SleepUI(Step.Pause);
  end;

  for i := 0 to Step.Keys.Count - 1 do
  begin
    VK := Byte(PtrUInt(Step.Keys[i]));
    PressKey(VK, hWin);
    Log('Нажата клавиша ' + KeyName(VK) + ' (' + Step.Title + ')');
    if i < Step.Keys.Count - 1 then
      SleepUI(KeyDelay);
  end;

  if Step.ClickOK then
  begin
    hOK := FindButtonOK(hWin);
    if hOK <> 0 then
    begin
      PostMessage(hOK, BM_CLICK_MSG, 0, 0);
      Log('Нажата кнопка OK в окне "' + Step.Title + '"');
    end
    else
    begin
      PressKey($0D, hWin);
      Log('Кнопка OK в окне "' + Step.Title + '" не найдена — нажат ENTER');
    end;
  end;

  if Step.PostDelay > 0 then
    SleepUI(Step.PostDelay);
end;

// Убираем из списка закрытые окна — новое окно (новый хэндл) будет обработан заново
procedure TForm1.PurgeProcessed;
var
  i: Integer;
begin
  i := ProcessedWins.Count - 1;
  while i >= 0 do
  begin
    if not IsWindow(HWND(ProcessedWins[i])) then
      ProcessedWins.Delete(i);
    Dec(i);
  end;
end;

// Проход сканирования: найти каждое окно из списка и обработать, если оно ещё не обработано
// ScanBusy — защита от рекурсии: паузы внутри обработки крутят ProcessMessages,
// скан-таймер не должен перезапустить проход
procedure TForm1.ScanPass;
var
  i: Integer;
  sp: TSeqStepPtr;
  hWin: HWND;
begin
  if ScanBusy then
    Exit;
  ScanBusy := True;
  try
    PurgeProcessed;
    for i := 0 to SeqSteps.Count - 1 do
    begin
      sp := TSeqStepPtr(SeqSteps[i]);
      hWin := FindByTitle(sp^.Title, sp^.Match = 'exact');
      if (hWin = 0) or not IsWindowVisible(hWin) then
        Continue;
      if ProcessedWins.IndexOf(Pointer(hWin)) >= 0 then
        Continue;
      ProcessWindow(sp^, hWin);
      ProcessedWins.Add(Pointer(hWin));
    end;
  finally
    ScanBusy := False;
  end;
end;

procedure TForm1.TimerScanTimer(Sender: TObject);
begin
  ScanPass;
end;

// Позиционирование формы по центру первого монитора (1024x768 на станке)
procedure TForm1.CenterOnPrimaryMonitor;
var
  scrW, scrH: Integer;
begin
  scrW := GetSystemMetrics(SM_CXSCREEN);
  scrH := GetSystemMetrics(SM_CYSCREEN);
  if (scrW <= 0) or (scrH <= 0) then
    Exit;
  Position := poDesigned;
  if Width > scrW then
    Width := scrW;
  if Height > scrH then
    Height := scrH;
  Left := (scrW - Width) div 2;
  Top := (scrH - Height) div 2;
  if Left < 0 then
    Left := 0;
  if Top < 0 then
    Top := 0;
end;

// Загрузка 16x16 иконки приложения (классический формат — читается в XP)
function LoadSmallAppIcon: HICON;
begin
  Result := LoadImageW(0, 'MAINICON', RT_GROUP_ICON, 16, 16, LR_SHARED);
  if Result = 0 then
    Result := LoadImageW(0, 'MAINICON', RT_GROUP_ICON, 32, 32, LR_SHARED);
  if Result = 0 then
    Result := LoadIcon(0, IDI_APPLICATION);
end;

// Загрузка параметров из config.ini
procedure TForm1.CreateTray;
var
  mi: TMenuItem;
  sTip: AnsiString;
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

  hSmallIcon := LoadSmallAppIcon;
  SendMessage(Handle, WM_SETICON, ICON_SMALL, hSmallIcon);

  FillChar(TrayData, SizeOf(TrayData), 0);
  TrayData.cbSize := SizeOf(TrayData);
  TrayData.Wnd := Self.Handle;
  TrayData.uID := 1;
  TrayData.uFlags := NIF_MESSAGE or NIF_ICON or NIF_TIP;
  TrayData.uCallbackMessage := WM_TRAYMSG;
  TrayData.hIcon := hSmallIcon;
  sTip := 'AutoErrosia';
  for i := 0 to Length(sTip) - 1 do
    TrayData.szTip[i] := AnsiChar(sTip[i]);
  TrayData.szTip[Length(sTip)] := #0;
  Shell_NotifyIconA(NIM_ADD, @TrayData);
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
  sec: string;
  sp: TSeqStepPtr;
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
    ReadyBit := ini.ReadInteger('Serial', 'ReadyBit', 15);
    TriggerMask := ini.ReadInteger('Serial', 'TriggerMask', 1 shl ReadyBit);
    if ReadyBit > 15 then
      ReadyBit := 15;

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

    ScanInterval := ini.ReadInteger('Sequence', 'ScanInterval', 200);
    SeqSteps.Clear;
    for i := 1 to ini.ReadInteger('Sequence', 'Count', 0) do
    begin
      sec := 'Step' + IntToStr(i);
      New(sp);
      sp^.Title := ini.ReadString(sec, 'Title', '');
      sp^.Match := LowerCase(ini.ReadString(sec, 'Match', 'contains'));
      sp^.Pause := ini.ReadInteger(sec, 'Pause', 1000);
      sp^.PostDelay := ini.ReadInteger(sec, 'PostDelay', 500);
      sp^.Keys := ParseKeyList(ini.ReadString(sec, 'Keys', ''));
      sp^.LogState := ini.ReadBool(sec, 'LogState', True);
      sp^.ClickOK := ini.ReadBool(sec, 'ClickOK', True);
      if sp^.Title = '' then
      begin
        sp^.Keys.Free;
        FreeMem(sp);
        Log('Секция [' + sec + ']: пустой Title — пропущена');
      end
      else
        SeqSteps.Add(sp);
    end;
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

// Цикл: режим сканирования окон; если окон нет — старый режим [Window]/[Keys]
procedure TForm1.ExecuteSequence;
begin
  if SeqSteps.Count > 0 then
    ScanPass
  else
    ExecuteLegacy;
end;

// Старый режим: одно окно, клавиши из [Keys]
procedure TForm1.ExecuteLegacy;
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
  SeqSteps := TList.Create;
  ProcessedWins := TList.Create;
  ScanBusy := False;
  LastState := 0;
  hCom := INVALID_HANDLE_VALUE;
  MaxLogLines := 2000;
  AllowClose := False;

  OnClose := @FormClose;

  LoadConfig;
  CenterOnPrimaryMonitor;
  Log('Монитор: ' + IntToStr(GetSystemMetrics(SM_CXSCREEN)) + 'x' +
    IntToStr(GetSystemMetrics(SM_CYSCREEN)) + '; окно: ' + IntToStr(Left) + ',' +
    IntToStr(Top) + ' ' + IntToStr(Width) + 'x' + IntToStr(Height));
  CreateTray;
  lblCfgPath.Caption := 'Файл: ' + ConfigFile;
  if SeqSteps.Count > 0 then
    Log('Режим: сканирование ' + IntToStr(SeqSteps.Count) + ' окон, интервал ' +
      IntToStr(ScanInterval) + ' мс')
  else
    Log('Режим: одиночное окно "' + WinTitle + '" (Window/Keys)');
  UpdateSysInfo;
  UpdateMemInfo;

  Log('Запуск программы. Конфигурация: ' + ConfigFile);
  Log(lblOS.Caption + '; ' + lblCpu.Caption + '; ' + lblMemTotal.Caption +
    '; ' + lblMemFree.Caption + '; ' + lblMemLoad.Caption + '; ' + lblAppMem.Caption);
  if OpenComPort(PortName) then
    Log('Порт ' + PortName + ' открыт, ' + IntToStr(BaudRate) + ' бод')
  else
    Log('Ошибка открытия порта ' + PortName);
  Log('Modbus: slave ' + IntToStr(SlaveID) + ', регистр ' + IntToStr(RegAddr) +
    ', маска ' + IntToHex(TriggerMask, 4) + ' (' + BitsToString(TriggerMask, ReadyBit) +
    '), сброс ' + IntToStr(ResetValue));

  Timer1.Interval := PollInterval; // Опрос Modbus
  Timer1.Enabled := True;
  TimerInfo.Interval := 1000;      // Обновление информации о памяти
  TimerInfo.Enabled := True;

  if SeqSteps.Count > 0 then
  begin
    ScanTimer := TTimer.Create(Self);
    ScanTimer.Interval := ScanInterval;
    ScanTimer.OnTimer := @TimerScanTimer;
    ScanTimer.Enabled := True;
  end;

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
var
  i: Integer;
  sp: TSeqStepPtr;
begin
  RemoveTray;
  if hCom <> INVALID_HANDLE_VALUE then
    CloseHandle(hCom);
  FreeAndNil(KeyList);
  for i := 0 to SeqSteps.Count - 1 do
  begin
    sp := TSeqStepPtr(SeqSteps[i]);
    sp^.Keys.Free;
    FreeMem(sp);
  end;
  FreeAndNil(SeqSteps);
  FreeAndNil(ProcessedWins);
end;

procedure TForm1.TimerInfoTimer(Sender: TObject);
begin
  UpdateMemInfo;
end;

procedure TForm1.Timer1Timer(Sender: TObject);
var
  CurrentVal: Word;
  Triggered: Boolean;
begin
  CurrentVal := 0;
  if ReadModbusRegister(SlaveID, RegAddr, CurrentVal) then
  begin
    // Срабатываем по фронту: биты маски не были взведены, теперь взведены
    Triggered := (CurrentVal and TriggerMask) = TriggerMask;
    if Triggered and ((LastState and TriggerMask) <> TriggerMask) then
    begin
      Timer1.Enabled := False; // Останавливаем таймер на время нажатий
      try
        Log('Сигнал готовности: ' + BitsToString(CurrentVal, ReadyBit));
        ExecuteSequence;
        if WriteModbusRegister(SlaveID, RegAddr, ResetValue) then
        begin
          LastState := ResetValue;
          Log('Регистр ' + IntToStr(RegAddr) + ' сброшен в ' + IntToStr(ResetValue));
        end
        else
        begin
          LastState := CurrentVal;
          Log('Не удалось сбросить регистр ' + IntToStr(RegAddr) +
            ' — следующее срабатывание только по новому фронту');
        end;
      finally
        Timer1.Enabled := True;
      end;
    end;
    if CurrentVal <> LastState then
      Log('Регистр ' + IntToStr(RegAddr) + ' = ' + IntToHex(CurrentVal, 4) +
        ' (' + BitsToString(CurrentVal, ReadyBit) + ')');
    LastState := CurrentVal;
  end;
end;

end.
