program wirecut;

{$mode objfpc}{$H+}

uses
  Interfaces,
  Forms, WMain;

begin
  Application.Scaled := True;
  Application.Initialize;
  Application.CreateForm(TFormMain, FormMain);
  Application.Run;
end.
