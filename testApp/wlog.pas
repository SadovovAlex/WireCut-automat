unit wlog;

{$mode objfpc}{$H+}

interface

uses
  Windows, SysUtils, Classes;

procedure LogLine(const Msg: string);

implementation

procedure LogLine(const Msg: string);
var
  S: RawByteString;
  hLog: THandle;
  w: DWORD;
begin
  S := UTF8Encode(FormatDateTime('dd.mm.yyyy hh:nn:ss', Now) + '  ' + Msg + sLineBreak);
  hLog := CreateFile(PChar(ExtractFilePath(ParamStr(0)) + 'wirecut.log'),
    GENERIC_WRITE, 0, nil, OPEN_ALWAYS, FILE_ATTRIBUTE_NORMAL, 0);
  if hLog <> INVALID_HANDLE_VALUE then
  begin
    SetFilePointer(hLog, 0, nil, FILE_END);
    WriteFile(hLog, S[1], Length(S), w, nil);
    CloseHandle(hLog);
  end;
end;

end.
