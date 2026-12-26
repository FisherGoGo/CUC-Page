; Built by tool/windows_setup.ps1 from the verified portable ZIP.
Unicode true
RequestExecutionLevel user
ManifestDPIAware true
SetCompressor /SOLID lzma
!include "MUI2.nsh"
!include "x64.nsh"
!include "LogicLib.nsh"
!define PRODUCT "传页 CUC-Page"
!define EXE "CUC-Page.exe"
!define REGKEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\CUC-Page"
!define HOMEPAGE "https://github.com/FisherGoGo/CUC-Page"
Name "${PRODUCT}"
OutFile "${OUTPUT}"
InstallDir "$LOCALAPPDATA\Programs\CUC-Page"
BrandingText "CUC-Page  ${VERSION}"
VIProductVersion "${VERSION}.${BUILD}"
VIAddVersionKey /LANG=2052 "ProductName" "${PRODUCT}"
VIAddVersionKey /LANG=2052 "FileDescription" "${PRODUCT} 安装程序"
VIAddVersionKey /LANG=2052 "FileVersion" "${VERSION}"
VIAddVersionKey /LANG=2052 "ProductVersion" "${VERSION}"
VIAddVersionKey /LANG=2052 "LegalCopyright" "CUC-Page"

!define MUI_ICON "${ICON}"
!define MUI_UNICON "${ICON}"
!define MUI_ABORTWARNING
!define MUI_WELCOMEPAGE_TITLE "安装 ${PRODUCT}"
!define MUI_WELCOMEPAGE_TEXT "在这台电脑上查看课表、考试、课程任务和学业进度。$\r$\n$\r$\n本程序只为当前 Windows 用户安装。继续前请关闭正在运行的传页。学校认证需要 Microsoft Edge WebView2 运行时。"
!define MUI_FINISHPAGE_RUN "$INSTDIR\${EXE}"
!define MUI_FINISHPAGE_RUN_NOTCHECKED
!define MUI_FINISHPAGE_RUN_TEXT "启动传页"
!define MUI_FINISHPAGE_LINK "在 GitHub 上查看更新"
!define MUI_FINISHPAGE_LINK_LOCATION "${HOMEPAGE}/releases/latest"
!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_COMPONENTS
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH
!define MUI_UNCONFIRMPAGE_TEXT_TOP "将移除传页的程序文件和快捷方式。登录状态、校园缓存和偏好设置会保留。若要清空校园数据，请先在应用内退出本机登录。"
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "SimpChinese"

Function .onInit
  ${IfNot} ${RunningX64}
    MessageBox MB_OK|MB_ICONSTOP "请在 64 位 Windows 上运行此安装包。" /SD IDOK
    Abort
  ${EndIf}
  SetShellVarContext current
  SetRegView 64
  ReadRegStr $0 HKCU "${REGKEY}" "InstallLocation"
  ${If} $0 != ""
    StrCpy $INSTDIR "$0"
  ${ElseIf} ${FileExists} "$INSTDIR\*.*"
    MessageBox MB_OK|MB_ICONSTOP "目标目录已有其他文件，请先移走原目录中的文件。$\r$\n$INSTDIR" /SD IDOK
    Abort
  ${EndIf}
FunctionEnd

!macro RequireClosed
  ${If} ${FileExists} "$INSTDIR\${EXE}"
    ClearErrors
    FileOpen $1 "$INSTDIR\${EXE}" a
    ${If} ${Errors}
      MessageBox MB_OK|MB_ICONSTOP "请先退出正在运行的传页，然后重试。" /SD IDOK
      Abort
    ${EndIf}
    FileClose $1
  ${EndIf}
!macroend

Section "传页主程序与开始菜单快捷方式" Main
  SectionIn RO
  !insertmacro RequireClosed
  SetOutPath "$INSTDIR"
  SetOverwrite on
  File /r "${STAGE}\*"
  WriteUninstaller "$INSTDIR\Uninstall.exe"
  CreateShortcut "$SMPROGRAMS\${PRODUCT}.lnk" "$INSTDIR\${EXE}"
  WriteRegStr HKCU "${REGKEY}" "DisplayName" "${PRODUCT}"
  WriteRegStr HKCU "${REGKEY}" "DisplayVersion" "${VERSION}"
  WriteRegStr HKCU "${REGKEY}" "Publisher" "FisherGoGo"
  WriteRegStr HKCU "${REGKEY}" "URLInfoAbout" "${HOMEPAGE}"
  WriteRegStr HKCU "${REGKEY}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "${REGKEY}" "DisplayIcon" "$INSTDIR\${EXE}"
  WriteRegStr HKCU "${REGKEY}" "UninstallString" '"$INSTDIR\Uninstall.exe"'
  WriteRegStr HKCU "${REGKEY}" "QuietUninstallString" '"$INSTDIR\Uninstall.exe" /S'
  WriteRegDWORD HKCU "${REGKEY}" "NoModify" 1
  WriteRegDWORD HKCU "${REGKEY}" "NoRepair" 1
  WriteRegDWORD HKCU "${REGKEY}" "EstimatedSize" ${KIB}
SectionEnd

Section "桌面快捷方式" Desktop
  WriteRegDWORD HKCU "${REGKEY}" "DesktopShortcut" 1
  CreateShortcut "$DESKTOP\${PRODUCT}.lnk" "$INSTDIR\${EXE}"
SectionEnd

!insertmacro MUI_FUNCTION_DESCRIPTION_BEGIN
  !insertmacro MUI_DESCRIPTION_TEXT ${Main} "为当前用户安装到 $INSTDIR，并添加开始菜单入口。"
  !insertmacro MUI_DESCRIPTION_TEXT ${Desktop} "在当前用户的桌面上添加一个传页快捷方式。"
!insertmacro MUI_FUNCTION_DESCRIPTION_END

Function un.onInit
  SetShellVarContext current
  SetRegView 64
  ReadRegStr $0 HKCU "${REGKEY}" "InstallLocation"
  ${If} $0 != $INSTDIR
    MessageBox MB_OK|MB_ICONSTOP "安装路径不匹配。请从系统的“已安装的应用”中卸载传页。" /SD IDOK
    Abort
  ${EndIf}
FunctionEnd

Section "Uninstall"
  !insertmacro RequireClosed
  ; Delete only shipped files. Never recursively delete an install directory.
  !include "${MANIFEST}"
  Delete "$SMPROGRAMS\${PRODUCT}.lnk"
  ReadRegDWORD $1 HKCU "${REGKEY}" "DesktopShortcut"
  ${If} $1 == 1
    Delete "$DESKTOP\${PRODUCT}.lnk"
  ${EndIf}
  DeleteRegKey HKCU "${REGKEY}"
  Delete "$INSTDIR\Uninstall.exe"
  RMDir "$INSTDIR"
SectionEnd
