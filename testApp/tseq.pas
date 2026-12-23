program tseq;
{$mode objfpc}{$H+}
uses Windows, SysUtils, Classes;

const
  BSC_GROUPBOX = $200;

var
  gSearchTitle: string;
  gSearchExact: Boolean;
  gFoundWin: HWND;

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

var
  h: HWND;
begin
  h := FindByTitle('Start---No.1', False);
  Writeln('found=', h, ' text=', ControlText(h), ' class=', ControlClass(h));
end.
