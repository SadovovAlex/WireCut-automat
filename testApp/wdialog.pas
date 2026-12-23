unit wdialog;

{$mode objfpc}{$H+}

interface

uses
  Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms, StdCtrls,
  ExtCtrls, WLog;

type

  { TFormDialog }

  TFormDialog = class(TForm)
    ImgIcon: TImage;
    LabelMsg: TLabel;
    LabelStatus: TLabel;
    procedure FormCreate(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure FormClose(Sender: TObject; var ACloseAction: TCloseAction);
  private
    Pressed: array[1..3] of Boolean;
    function AllPressed: Boolean;
    procedure Mark(n: Integer);
  end;

implementation

{$R *.lfm}

function TFormDialog.AllPressed: Boolean;
begin
  Result := Pressed[1] and Pressed[2] and Pressed[3];
end;

procedure TFormDialog.Mark(n: Integer);
begin
  if (n < 1) or (n > 3) then Exit;
  if Pressed[n] then Exit;
  Pressed[n] := True;
  LogLine('нажата клавиша ' + IntToStr(n));
  LabelStatus.Caption := LabelStatus.Caption + IntToStr(n) + ' ';
  if AllPressed then
    Close;
end;

procedure TFormDialog.FormClose(Sender: TObject; var ACloseAction: TCloseAction);
begin
  ACloseAction := caHide;
end;

procedure TFormDialog.FormCreate(Sender: TObject);
begin
  KeyPreview := True;
  Position := poScreenCenter;
  ImgIcon.Picture.Icon.Handle := LoadIcon(0, IDI_EXCLAMATION);
  LabelStatus.Caption := 'Ожидание: ';
end;

procedure TFormDialog.FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if (Key >= Ord('1')) and (Key <= Ord('3')) then
  begin
    Mark(Key - Ord('1') + 1);
    Key := 0;
  end;
end;

procedure TFormDialog.FormShow(Sender: TObject);
begin
  Pressed[1] := False;
  Pressed[2] := False;
  Pressed[3] := False;
  LabelStatus.Caption := 'Ожидание: ';
  Self.SetFocus;
end;

end.

