Unicode True
!include "MUI2.nsh"
!include "x64.nsh"
!include "LogicLib.nsh"
Name "DeckPort 1.2"
OutFile "..\dist\DeckPort-1.2-Windows-x64-Setup.exe"
RequestExecutionLevel user
InstallDir "$LOCALAPPDATA\Programs\DeckPort"
SetCompressor /SOLID lzma
Icon "DeckPort.ico"
UninstallIcon "DeckPort.ico"
VIProductVersion "1.2.0.0"
VIAddVersionKey "ProductName" "DeckPort"
VIAddVersionKey "FileDescription" "DeckPort 1.2 Setup"
VIAddVersionKey "FileVersion" "1.2.0"
VIAddVersionKey "LegalCopyright" "DeckPort contributors · GPL-3.0-only"
!define APPKEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\DeckPort"
!define BIN "bin\Release\net48"
!define MUI_ABORTWARNING
!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_INSTFILES
!define MUI_FINISHPAGE_RUN "$INSTDIR\DeckPort.exe"
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "Russian"
!insertmacro MUI_LANGUAGE "English"

!macro CheckRunning
  System::Call 'kernel32::OpenMutexW(i 0x100000, i 0, w "Local\DeckPort.DDJ400") p.r0'
  ${If} $0 != 0
    System::Call 'kernel32::CloseHandle(p r0)'
    MessageBox MB_OK|MB_ICONEXCLAMATION "Закройте DeckPort и повторите попытку. Please close DeckPort first." /SD IDOK
    Abort
  ${EndIf}
!macroend
Function .onInit
  ${IfNot} ${RunningX64}
    MessageBox MB_OK|MB_ICONSTOP "DeckPort requires 64-bit Windows." /SD IDOK
    Abort
  ${EndIf}
  !insertmacro CheckRunning
FunctionEnd
Function un.onInit
  !insertmacro CheckRunning
FunctionEnd

Section "DeckPort"
  SetShellVarContext current
  SetOutPath "$INSTDIR"
  File "${BIN}\DeckPort.exe"
  File "${BIN}\DeckPort.exe.config"
  File "${BIN}\Microsoft.Web.WebView2.Core.dll"
  File "${BIN}\Microsoft.Web.WebView2.WinForms.dll"
  File "${BIN}\NAudio.Core.dll"
  File "${BIN}\NAudio.Wasapi.dll"
  File "${BIN}\NAudio.Midi.dll"
  SetOutPath "$INSTDIR\runtimes\win-x64\native"
  File "${BIN}\runtimes\win-x64\native\WebView2Loader.dll"
  SetOutPath "$INSTDIR\UI"
  File "${BIN}\UI\index.html"
  File "${BIN}\UI\style.css"
  File "${BIN}\UI\app.js"
  File "${BIN}\UI\level.js"
  File "${BIN}\UI\transport.js"
  SetOutPath "$INSTDIR\Notices"
  File "${BIN}\Notices\LICENSE"
  File "${BIN}\Notices\THIRD_PARTY_NOTICES.md"
  File "${BIN}\Notices\WebView2-LICENSE.txt"
  File "${BIN}\Notices\WebView2-NOTICE.txt"
  File "${BIN}\Notices\NAudio-LICENSE.txt"
  SetOutPath "$INSTDIR"
  WriteUninstaller "$INSTDIR\Uninstall.exe"
  CreateShortcut "$SMPROGRAMS\DeckPort.lnk" "$INSTDIR\DeckPort.exe"
  WriteRegStr HKCU "${APPKEY}" "DisplayName" "DeckPort"
  WriteRegStr HKCU "${APPKEY}" "DisplayVersion" "1.2"
  WriteRegStr HKCU "${APPKEY}" "DisplayIcon" "$INSTDIR\DeckPort.exe"
  WriteRegStr HKCU "${APPKEY}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "${APPKEY}" "Publisher" "DeckPort contributors"
  WriteRegStr HKCU "${APPKEY}" "URLInfoAbout" "https://github.com/ilya-120/DeckPort"
  WriteRegStr HKCU "${APPKEY}" "UninstallString" '"$INSTDIR\Uninstall.exe"'
  WriteRegDWORD HKCU "${APPKEY}" "NoModify" 1
  WriteRegDWORD HKCU "${APPKEY}" "NoRepair" 1
SectionEnd

Section "Uninstall"
  SetShellVarContext current
  Delete "$SMPROGRAMS\DeckPort.lnk"
  DeleteRegKey HKCU "${APPKEY}"
  Delete "$INSTDIR\DeckPort.exe"
  Delete "$INSTDIR\DeckPort.exe.config"
  Delete "$INSTDIR\Microsoft.Web.WebView2.Core.dll"
  Delete "$INSTDIR\Microsoft.Web.WebView2.WinForms.dll"
  Delete "$INSTDIR\NAudio.Core.dll"
  Delete "$INSTDIR\NAudio.Wasapi.dll"
  Delete "$INSTDIR\NAudio.Midi.dll"
  Delete "$INSTDIR\runtimes\win-x64\native\WebView2Loader.dll"
  RMDir "$INSTDIR\runtimes\win-x64\native"
  RMDir "$INSTDIR\runtimes\win-x64"
  RMDir "$INSTDIR\runtimes"
  Delete "$INSTDIR\UI\index.html"
  Delete "$INSTDIR\UI\style.css"
  Delete "$INSTDIR\UI\app.js"
  Delete "$INSTDIR\UI\level.js"
  Delete "$INSTDIR\UI\transport.js"
  RMDir "$INSTDIR\UI"
  Delete "$INSTDIR\Notices\LICENSE"
  Delete "$INSTDIR\Notices\THIRD_PARTY_NOTICES.md"
  Delete "$INSTDIR\Notices\WebView2-LICENSE.txt"
  Delete "$INSTDIR\Notices\WebView2-NOTICE.txt"
  Delete "$INSTDIR\Notices\NAudio-LICENSE.txt"
  RMDir "$INSTDIR\Notices"
  Delete "$INSTDIR\Uninstall.exe"
  RMDir "$INSTDIR"
SectionEnd
