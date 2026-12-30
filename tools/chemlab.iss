#ifndef AppVersion
  #error AppVersion required
#endif
#ifndef SourceDir
  #error SourceDir required
#endif
[Setup]
AppId={{AA3A7758-B7EA-468C-BCBB-2BFCB05D7D57}
AppName=ChemLab
AppVersion={#AppVersion}
AppPublisher=Hexor
AppPublisherURL=https://github.com/house-of-vanity/ChemLab
DefaultDirName={localappdata}\Programs\ChemLab
DefaultGroupName=ChemLab
UninstallDisplayIcon={app}\ChemLab.exe
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputBaseFilename=chemlab-setup-{#AppVersion}-x86_64
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
DisableProgramGroupPage=yes
CloseApplications=yes
RestartApplications=no
#ifdef NvidiaLicenseFile
LicenseFile={#NvidiaLicenseFile}
#endif

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\ChemLab"; Filename: "{app}\ChemLab.exe"; WorkingDir: "{app}"


#ifdef NvidiaLicenseFile
[Code]
function InitializeSetup(): Boolean;
var
  I: Integer;
begin
  Result := not WizardSilent;
  if Result then Exit;
  for I := 1 to ParamCount do
    if CompareText(ParamStr(I), '/ACCEPTNVIDIAEULA') = 0 then
    begin
      Result := True;
      Exit;
    end;
  Log('NVIDIA SDK license requires explicit acceptance for silent installation.');
end;
#endif
