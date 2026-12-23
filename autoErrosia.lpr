program autoErrosia;

{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX}
  cthreads,
  {$ENDIF}
  {$IFDEF HASAMIGA}
  athreads,
  {$ENDIF}
  Interfaces, // this includes the LCL widgetset
  Windows, Forms, Unit1
  { you can add units after this };

{$R *.res}

var
  hMutex: THandle;

begin
  hMutex := CreateMutex(nil, False, 'WrSoft.Rusmash.AutoErrosia.SingleInstance');
  if (hMutex <> 0) and (GetLastError = ERROR_ALREADY_EXISTS) then
  begin
    MessageBox(0, 'Приложение уже запущено, рабочая копия выполняется.', 'AutoErrosia',
      MB_OK or MB_ICONINFORMATION);
    Halt(0);
  end;
  RequireDerivedFormResource:=True;
  Application.Scaled:=True;
  {$PUSH}{$WARN 5044 OFF}
  Application.MainFormOnTaskbar:=True;
  {$POP}
  Application.Initialize;
  Application.CreateForm(TForm1, Form1);
  Application.Run;
end.

