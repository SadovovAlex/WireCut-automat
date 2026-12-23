unit wmain;

{$mode objfpc}{$H+}

interface

uses
  Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms, StdCtrls,
  ExtCtrls, WDialog, WLog;

type

  { TFormMain }

  TFormMain = class(TForm)
    LabelHead: TLabel;
    LabelStatus: TLabel;
    TimerShow: TTimer;
    procedure FormCreate(Sender: TObject);
    procedure TimerShowTimer(Sender: TObject);
  private
    Dialog: TFormDialog;
    procedure ArmTimer;
    procedure DialogClosed(Sender: TObject; var ACloseAction: TCloseAction);
  end;

var
  FormMain: TFormMain;

implementation

{$R *.lfm}

procedure TFormMain.ArmTimer;
begin
  TimerShow.Enabled := False;
  TimerShow.Interval := 15000 + Random(5001); // 15..20 сек
  LabelStatus.Caption := 'Следующее сообщение через: ' +
    IntToStr(TimerShow.Interval div 1000) + ' сек';
  TimerShow.Enabled := True;
end;

procedure TFormMain.DialogClosed(Sender: TObject; var ACloseAction: TCloseAction);
begin
  LogLine('диалог закрыт (нажаты 1, 2, 3)');
  LabelStatus.Caption := 'Сообщение закрыто (нажаты 1, 2, 3)';
  ArmTimer;
end;

procedure TFormMain.FormCreate(Sender: TObject);
begin
  Randomize;
  Dialog := TFormDialog.Create(Self);
  Dialog.OnClose := @DialogClosed;
  ArmTimer;
end;

procedure TFormMain.TimerShowTimer(Sender: TObject);
begin
  TimerShow.Enabled := False;
  LogLine('сообщение показано (окно через ' + IntToStr(TimerShow.Interval div 1000) + ' сек после открытия)');
  LabelStatus.Caption := 'Сообщение открыто, ожидаю 1, 2, 3';
  Dialog.ShowModal;
end;

end.

