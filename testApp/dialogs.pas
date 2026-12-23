program dialogs;
{$mode objfpc}{$H+}
uses Windows, SysUtils;

const
  ID_R1 = 1;
  ID_R2 = 2;
  ID_CHK = 3;
  ID_EDIT = 4;
  ID_OK = 5;
  BSG = $7;
  BSAR = $9;
  BSAC = $3;
  BSDP = $1;
  TMR = 1;
  DELAY_MS = 2000;

var
  gWin: HWND;
  gHost: HWND;
  gStage: Integer;

function CreateStart(title: PWideChar; x: Integer): HWND; forward;
function CreateSimple(title: PWideChar; x: Integer): HWND; forward;

procedure LogLine(const s: string);
var
  f: THandle;
  w: DWORD;
  u: UTF8String;
begin
  u := UTF8Encode(FormatDateTime('hh:nn:ss', Now) + ' ' + s + sLineBreak);
  f := CreateFile(PChar(ExtractFilePath(ParamStr(0)) + 'dlg.log'), GENERIC_WRITE, 0, nil,
    OPEN_ALWAYS, FILE_ATTRIBUTE_NORMAL, 0);
  if f <> INVALID_HANDLE_VALUE then
  begin
    SetFilePointer(f, 0, nil, FILE_END);
    WriteFile(f, u[1], Length(u), w, nil);
    CloseHandle(f);
  end;
end;

function MakeCtrl(hParent: HWND; cls, txt: PWideChar; x, y, w, h: Integer;
  style: DWORD; id: Integer): HWND;
begin
  Result := CreateWindowExW(0, cls, txt, WS_CHILD or WS_VISIBLE or style,
    x, y, w, h, hParent, HMENU(id), 0, nil);
end;

function WinText(h: HWND): string;
var
  buf: array[0..255] of WideChar;
begin
  FillChar(buf, SizeOf(buf), 0);
  GetWindowTextW(h, buf, 256);
  Result := buf;
end;

function WndProc(h: HWND; msg: UINT; wp: WPARAM; lp: LPARAM): LRESULT; stdcall;
var
  pid: Word;
begin
  Result := 0;
  case msg of
    WM_COMMAND:
    begin
      pid := Word(wp and $FFFF);
      if pid = ID_OK then
      begin
        LogLine('OK clicked in "' + WinText(h) + '"');
        DestroyWindow(h);
        SetTimer(gHost, TMR, DELAY_MS, nil);
      end;
    end;
    WM_CHAR:
    begin
      if (LongInt(wp) >= 49) and (LongInt(wp) <= 52) then
        LogLine('key ' + Char(Byte(wp)) + ' in "' + WinText(h) + '"');
    end;
    WM_TIMER:
    begin
      KillTimer(h, TMR);
      case gStage of
        1: gWin := CreateSimple('Alarm', 250);
        2: gWin := CreateStart('Start---No.1', 300);
        3: gWin := CreateSimple('WindCard', 500);
      else
        PostQuitMessage(0);
        Exit;
      end;
      Inc(gStage);
    end;
    WM_DESTROY:
      LogLine('window destroyed: ' + WinText(h));
  else
    Result := DefWindowProcW(h, msg, wp, lp);
  end;
end;

function CreateStart(title: PWideChar; x: Integer): HWND;
var
  r1, chk, ed: HWND;
begin
  Result := CreateWindowExW(0, 'DlgTestWin', title, WS_OVERLAPPEDWINDOW,
    x, 60, 430, 350, 0, 0, 0, nil);
  MakeCtrl(Result, 'Button', 'Start Group', 10, 10, 400, 90, BSG, 10);
  r1 := MakeCtrl(Result, 'Button', 'Start', 30, 40, 80, 24, BSAR, ID_R1);
  MakeCtrl(Result, 'Button', 'Stop', 120, 40, 80, 24, BSAR, ID_R2);
  chk := MakeCtrl(Result, 'Button', 'Swap Direction At Loop', 20, 110, 200, 24, BSAC, ID_CHK);
  SendMessageW(r1, BM_SETCHECK, 1, 0);
  SendMessageW(chk, BM_SETCHECK, 1, 0);
  ed := MakeCtrl(Result, 'Edit', '200', 120, 140, 60, 24, WS_BORDER, ID_EDIT);
  SendMessageW(ed, WM_SETTEXT, 0, LPARAM(PWideChar('200')));
  MakeCtrl(Result, 'Static', 'Steps', 190, 144, 50, 20, 0, 11);
  MakeCtrl(Result, 'Button', 'Close', 250, 300, 80, 26, BSDP, 12);
  MakeCtrl(Result, 'Button', 'OK', 330, 300, 80, 26, BSDP, ID_OK);
  ShowWindow(Result, SW_SHOW);
  LogLine('created: ' + title);
end;

function CreateSimple(title: PWideChar; x: Integer): HWND;
begin
  Result := CreateWindowExW(0, 'DlgTestWin', title, WS_OVERLAPPEDWINDOW,
    x, 100, 320, 180, 0, 0, 0, nil);
  MakeCtrl(Result, 'Static', 'The current command is set', 20, 20, 280, 40, 0, 11);
  MakeCtrl(Result, 'Button', '1-2-3-4', 20, 70, 60, 26, BSDP, 12);
  MakeCtrl(Result, 'Button', 'OK', 220, 120, 80, 26, BSDP, ID_OK);
  ShowWindow(Result, SW_SHOW);
  LogLine('created: ' + title);
end;

procedure RegisterDlgClass;
var
  wc: TWndClassW;
begin
  FillChar(wc, SizeOf(wc), 0);
  wc.style := CS_HREDRAW or CS_VREDRAW;
  wc.lpfnWndProc := @WndProc;
  wc.hInstance := 0;
  wc.hCursor := LoadCursor(0, IDC_ARROW);
  wc.hbrBackground := GetStockObject(WHITE_BRUSH);
  wc.lpszClassName := 'DlgTestWin';
  RegisterClassW(wc);
end;

var
  msg: TMsg;
begin
  RegisterDlgClass;
  gHost := CreateWindowExW(0, 'DlgTestWin', 'DlgHost', 0,
    -32000, -32000, 1, 1, 0, 0, 0, nil);
  gWin := CreateStart('Start---No.1', 60);
  gStage := 1;
  while GetMessageW(msg, 0, 0, 0) do
  begin
    TranslateMessage(msg);
    DispatchMessageW(msg);
  end;
  LogLine('end');
end.
