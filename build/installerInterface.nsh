# A dark, single-page interface for the installer. The uninstaller keeps the default pages.
!include LogicLib.nsh
!include nsDialogs.nsh
!include WinMessages.nsh
!include FileFunc.nsh

!define COLOR_BACKGROUND 000000
!define COLOR_TEXT FFFFFF
!define COLOR_SECONDARY_TEXT A3A3A3

# GDI+ colors use the ARGB format.
!define ARGB_BLACK 0xFF000000
!define ARGB_WHITE 0xFFFFFFFF
!define ARGB_WHITE_HOVER 0xFFD4D4D4
!define ARGB_WHITE_PRESSED 0xFFA8A8A8
!define ARGB_CONTROL 0xFF1C1C1C
!define ARGB_CONTROL_HOVER 0xFF303030
!define ARGB_CONTROL_PRESSED 0xFF404040
!define ARGB_CONTROL_BORDER 0xFF454545
!define ARGB_CLOSE_HOVER 0xFFE81123
!define ARGB_CLOSE_PRESSED 0xFF9B0B17

!define WINDOW_WIDTH 560
!define WINDOW_HEIGHT 364
!define /math REQUIRED_MEGABYTES ${APP_64_UNPACKED_SIZE} / 1024

# The native border of a button is outside the visible region of the button.
!define HIDDEN_BORDER 6

Var dpi
Var titleFont
Var textFont
Var pageDialog
Var pathLabel
Var spaceLabel
Var availableMegabytes
Var changeButton
Var installButton
Var minimizeButton
Var closeButton
Var openCheckbox
Var openWhenReady

!macro scale output pixels
  IntOp ${output} ${pixels} * $dpi
  IntOp ${output} ${output} / 96
!macroend

# Image macros keep the device context in $1, the bitmap in $2, and the GDI+ graphics in $4.
!macro beginImage width height background
  System::Call 'user32::GetDC(p 0) p .r0'
  System::Call 'gdi32::CreateCompatibleDC(p r0) p .r1'
  System::Call 'user32::ReleaseDC(p 0, p r0)'
  # GDI text clears the alpha channel of a 32-bit image. A 24-bit image has no alpha channel.
  System::Call '*(i 40, i ${width}, i ${height}, &i2 1, &i2 24, i 0, i 0, i 0, i 0, i 0, i 0) p .r0'
  System::Call 'gdi32::CreateDIBSection(p r1, p r0, i 0, *p .r3, p 0, i 0) p .r2'
  System::Free $0
  System::Call 'gdi32::SelectObject(p r1, p r2) p .r3'
  System::Call 'gdiplus::GdipCreateFromHDC(p r1, *p .r4)'
  System::Call 'gdiplus::GdipSetSmoothingMode(p r4, i 4)'
  System::Call 'gdiplus::GdipSetInterpolationMode(p r4, i 7)'
  System::Call 'gdiplus::GdipGraphicsClear(p r4, i ${background})'
!macroend

# The angles are the bits of 32-bit floating-point numbers: 180, 270, 0, and 90.
!macro drawRoundedRectangle y width height radius fill border
  !insertmacro scale $6 ${radius}
  IntOp $6 $6 * 2
  IntOp $7 ${width} - $6
  IntOp $7 $7 - 1
  IntOp $8 ${y} + ${height}
  IntOp $8 $8 - $6
  IntOp $8 $8 - 1
  System::Call 'gdiplus::GdipCreatePath(i 0, *p .r5)'
  System::Call 'gdiplus::GdipAddPathArcI(p r5, i 0, i ${y}, i r6, i r6, i 0x43340000, i 0x42B40000)'
  System::Call 'gdiplus::GdipAddPathArcI(p r5, i r7, i ${y}, i r6, i r6, i 0x43870000, i 0x42B40000)'
  System::Call 'gdiplus::GdipAddPathArcI(p r5, i r7, i r8, i r6, i r6, i 0, i 0x42B40000)'
  System::Call 'gdiplus::GdipAddPathArcI(p r5, i 0, i r8, i r6, i r6, i 0x42B40000, i 0x42B40000)'
  System::Call 'gdiplus::GdipClosePathFigure(p r5)'
  System::Call 'gdiplus::GdipCreateSolidFill(i ${fill}, *p .r6)'
  System::Call 'gdiplus::GdipFillPath(p r4, p r6, p r5)'
  System::Call 'gdiplus::GdipDeleteBrush(p r6)'
  System::Call 'gdiplus::GdipCreatePen1(i ${border}, i 0x3F800000, i 2, *p .r6)'
  System::Call 'gdiplus::GdipDrawPath(p r4, p r6, p r5)'
  System::Call 'gdiplus::GdipDeletePen(p r6)'
  System::Call 'gdiplus::GdipDeletePath(p r5)'
!macroend

# GDI+ must release the device context before GDI draws text on it.
!macro endShapes
  System::Call 'gdiplus::GdipDeleteGraphics(p r4)'
!macroend

!macro drawText left right bottom color format text
  System::Call 'gdi32::SelectObject(p r1, p $textFont) p .r5'
  System::Call 'gdi32::SetBkMode(p r1, i 1)'
  System::Call 'gdi32::SetTextColor(p r1, i ${color})'
  System::Call '*(i ${left}, i 0, i ${right}, i ${bottom}) p .r6'
  System::Call 'user32::DrawTextW(p r1, w "${text}", i -1, p r6, i ${format})'
  System::Free $6
  System::Call 'gdi32::SelectObject(p r1, p r5)'
!macroend

!macro endImage
  System::Call 'gdi32::SelectObject(p r1, p r3)'
  System::Call 'gdi32::DeleteDC(p r1)'
!macroend

# A native button keeps the keyboard and screen reader functions. Only its image is visible.
!macro createButton output style x y width height text
  !insertmacro scale $0 ${x}
  !insertmacro scale $1 ${y}
  !insertmacro scale $2 ${width}
  !insertmacro scale $3 ${height}
  IntOp $4 $2 + ${HIDDEN_BORDER}
  IntOp $5 $3 + ${HIDDEN_BORDER}
  IntOp $0 $0 - ${HIDDEN_BORDER}
  IntOp $1 $1 - ${HIDDEN_BORDER}
  IntOp $2 $4 + ${HIDDEN_BORDER}
  IntOp $3 $5 + ${HIDDEN_BORDER}
  nsDialogs::CreateControl BUTTON ${style} 0 0 0 $2 $3 "${text}"
  Pop ${output}
  # nsDialogs measures a negative position from the opposite edge. Thus set the position here.
  System::Call 'user32::MoveWindow(p ${output}, i r0, i r1, i r2, i r3, i 0)'
  # The class style CS_PARENTDC lets a button draw outside its visible region. Remove this style.
  System::Call 'user32::GetClassLong(p ${output}, i -26) i .r0'
  IntOp $0 $0 & 0xFFFFFF7F
  System::Call 'user32::SetClassLong(p ${output}, i -26, i r0)'
  System::Call 'gdi32::CreateRectRgn(i ${HIDDEN_BORDER}, i ${HIDDEN_BORDER}, i r4, i r5) p .r0'
  System::Call 'user32::SetWindowRgn(p ${output}, p r0, i 1)'
!macroend

# Each button has 1 image for each state: normal, hover, and pressed.
!macro storeStateImage button state
  System::Call 'user32::GetPropW(p ${button}, w "${state}") p .r0'
  System::Call 'user32::SetPropW(p ${button}, w "${state}", p r2)'
  ${if} $0 <> 0
    System::Call 'gdi32::DeleteObject(p r0)'
  ${endIf}
!macroend

!macro drawPushButton button state text fill border textColor
  !insertmacro beginImage $R0 $R1 ${ARGB_BLACK}
  !insertmacro drawRoundedRectangle 0 $R0 $R1 5 ${fill} ${border}
  !insertmacro endShapes
  !insertmacro drawText 0 $R0 $R1 ${textColor} 0x25 "${text}"
  !insertmacro endImage
  !insertmacro storeStateImage ${button} ${state}
!macroend

!macro createPushButton output x y width height text
  !insertmacro createButton ${output} 0x50010080 ${x} ${y} ${width} ${height} "${text}"
  !insertmacro scale $R0 ${width}
  !insertmacro scale $R1 ${height}
!macroend

# The pen is in $5.
!macro drawLine x1 y1 x2 y2
  !insertmacro scale $6 ${x1}
  !insertmacro scale $7 ${y1}
  !insertmacro scale $8 ${x2}
  !insertmacro scale $R2 ${y2}
  System::Call 'gdiplus::GdipDrawLineI(p r4, p r5, i r6, i r7, i r8, i R2)'
!macroend

!macro drawWindowButton button state top bottom background
  !insertmacro beginImage $R0 $R1 ${background}
  # The pen widths are the bits of the floating-point numbers 1 and 2.
  StrCpy $6 0x3F800000
  ${if} $dpi >= 144
    StrCpy $6 0x40000000
  ${endIf}
  System::Call 'gdiplus::GdipCreatePen1(i ${ARGB_WHITE}, i r6, i 2, *p .r5)'
  !insertmacro drawLine 18 ${top} 28 ${bottom}
  !insertmacro drawLine 18 ${bottom} 28 ${top}
  System::Call 'gdiplus::GdipDeletePen(p r5)'
  !insertmacro endShapes
  !insertmacro endImage
  !insertmacro storeStateImage ${button} ${state}
!macroend

# These buttons replace the buttons of the title bar. The symbol is a line, or a cross of 2 lines.
!macro createWindowButton output x name top bottom hoverColor pressedColor onClick
  !insertmacro createButton ${output} 0x50010080 ${x} 0 46 32 "${name}"
  !insertmacro scale $R0 46
  !insertmacro scale $R1 32
  !insertmacro drawWindowButton ${output} "normal" ${top} ${bottom} ${ARGB_BLACK}
  !insertmacro drawWindowButton ${output} "hover" ${top} ${bottom} ${hoverColor}
  !insertmacro drawWindowButton ${output} "pressed" ${top} ${bottom} ${pressedColor}
  ${NSD_OnClick} ${output} ${onClick}
!macroend

!macro createLabel output x y width height text font color
  !insertmacro scale $0 ${x}
  !insertmacro scale $1 ${y}
  !insertmacro scale $2 ${width}
  !insertmacro scale $3 ${height}
  # The style 0x8000 shortens a path that is too long.
  System::Call 'user32::CreateWindowEx(i 0, w "STATIC", w "${text}", i 0x50008080, i r0, i r1, i r2, i r3, p $pageDialog, p 0, p 0, p 0) p .r4'
  SendMessage $4 ${WM_SETFONT} ${font} 1
  SetCtlColors $4 ${color} ${COLOR_BACKGROUND}
  StrCpy ${output} $4
!macroend

!macro createHeader title
  !insertmacro createLabel $9 32 46 384 42 "${title}" $titleFont ${COLOR_TEXT}
  !ifdef COMPANY_NAME
    !insertmacro createLabel $9 32 98 384 20 "Publisher: ${COMPANY_NAME}" $textFont ${COLOR_SECONDARY_TEXT}
    !insertmacro createLabel $9 32 122 384 20 "Version: ${VERSION}" $textFont ${COLOR_SECONDARY_TEXT}
  !else
    !insertmacro createLabel $9 32 98 384 20 "Version: ${VERSION}" $textFont ${COLOR_SECONDARY_TEXT}
  !endif
  Call createLogo
!macroend

!macro customHeader
  ManifestDPIAware true
!macroend

!define MUI_CUSTOMFUNCTION_GUIINIT setUpWindow

!macro customWelcomePage
  Page custom openStartPage

  # The plugin for this check is not available before this macro.
  Function openStartPage
    ${ifNot} ${isUpdated}
      Call showStartPage
    ${endIf}
  FunctionEnd
!macroend

!macro customPageAfterChangeDir
  !define MUI_PAGE_CUSTOMFUNCTION_SHOW showProgressPage
!macroend

# The window closes when the installation is complete. There is no finish page.
!macro customFinishPage
  AutoCloseWindow true

  Function .onInstSuccess
    ${ifNot} ${Silent}
    ${andIf} $openWhenReady == 1
      ${StdUtils.ExecShellAsUser} $0 "$launchLink" "open" ""
    ${endIf}
  FunctionEnd
!macroend

Function setUpWindow
  StrCpy $openWhenReady 1
  InitPluginsDir
  File "/oname=$PLUGINSDIR\logo.png" "${BUILD_RESOURCES_DIR}\icon.png"

  System::Call 'user32::GetDC(p 0) p .r0'
  System::Call 'gdi32::GetDeviceCaps(p r0, i 88) i .r1'
  System::Call 'user32::ReleaseDC(p 0, p r0)'
  StrCpy $dpi $1
  !ifdef TEST_DPI
    StrCpy $dpi ${TEST_DPI}
  !endif

  System::Call '*(i 1, p 0, i 0, i 0) p .r0'
  System::Call 'gdiplus::GdiplusStartup(*p .r1, p r0, p 0)'
  System::Free $0

  !insertmacro scale $0 -28
  System::Call 'gdi32::CreateFontW(i r0, i 0, i 0, i 0, i 600, i 0, i 0, i 0, i 1, i 0, i 0, i 5, i 0, w "Segoe UI Semibold") p .r1'
  StrCpy $titleFont $1
  !insertmacro scale $0 -14
  System::Call 'gdi32::CreateFontW(i r0, i 0, i 0, i 0, i 400, i 0, i 0, i 0, i 1, i 0, i 0, i 5, i 0, w "Segoe UI") p .r1'
  StrCpy $textFont $1

  SetCtlColors $HWNDPARENT "" ${COLOR_BACKGROUND}
  # The class style CS_DROPSHADOW adds a shadow.
  System::Call 'user32::GetClassLong(p $HWNDPARENT, i -26) i .r0'
  IntOp $0 $0 | 0x20000
  System::Call 'user32::SetClassLong(p $HWNDPARENT, i -26, i r0)'

  !insertmacro scale $2 ${WINDOW_WIDTH}
  !insertmacro scale $3 ${WINDOW_HEIGHT}
  GetDlgItem $0 $HWNDPARENT 1018
  System::Call 'user32::MoveWindow(p r0, i 0, i 0, i r2, i r3, i 0)'

  # Windows animates only a window that has a title bar. Keep the title bar, but show only the client area.
  System::Call 'user32::GetWindowLong(p $HWNDPARENT, i -16) i .r0'
  System::Call 'user32::GetWindowLong(p $HWNDPARENT, i -20) i .r1'
  System::Call '*(i 0, i 0, i r2, i r3) p .r4'
  System::Call 'user32::AdjustWindowRectEx(p r4, i r0, i 0, i r1)'
  System::Call '*$4(i .r5, i .r6, i .r7, i .r8)'
  System::Free $4
  IntOp $7 $7 - $5
  IntOp $8 $8 - $6
  System::Call 'user32::GetSystemMetrics(i 0) i .r0'
  System::Call 'user32::GetSystemMetrics(i 1) i .r1'
  IntOp $0 $0 - $2
  IntOp $0 $0 / 2
  IntOp $0 $0 + $5
  IntOp $1 $1 - $3
  IntOp $1 $1 / 2
  IntOp $1 $1 + $6
  System::Call 'user32::SetWindowPos(p $HWNDPARENT, p 0, i r0, i r1, i r7, i r8, i 0x24)'
  IntOp $5 0 - $5
  IntOp $6 0 - $6
  IntOp $2 $2 + $5
  IntOp $3 $3 + $6
  System::Call 'gdi32::CreateRectRgn(i r5, i r6, i r2, i r3) p .r0'
  System::Call 'user32::SetWindowRgn(p $HWNDPARENT, p r0, i 1)'
FunctionEnd

Function hideDefaultControls
  ${For} $0 1 3
    GetDlgItem $1 $HWNDPARENT $0
    ShowWindow $1 ${SW_HIDE}
  ${Next}
  StrCpy $0 0
  ${Do}
    FindWindow $0 "Static" "" $HWNDPARENT $0
    ${if} $0 = 0
      ${ExitDo}
    ${endIf}
    ShowWindow $0 ${SW_HIDE}
  ${Loop}
FunctionEnd

# The image has a transparent margin. Draw only the visible part of the logo.
# The logo and the buttons below it have the same horizontal center.
Function createLogo
  !insertmacro scale $R0 88
  !insertmacro scale $R1 76
  !insertmacro beginImage $R0 $R1 ${ARGB_BLACK}
  !insertmacro scale $6 -27
  !insertmacro scale $7 -33
  !insertmacro scale $8 142
  System::Call 'gdiplus::GdipLoadImageFromFile(w "$PLUGINSDIR\logo.png", *p .r5)'
  System::Call 'gdiplus::GdipDrawImageRectI(p r4, p r5, i r6, i r7, i r8, i r8)'
  System::Call 'gdiplus::GdipDisposeImage(p r5)'
  !insertmacro endShapes
  !insertmacro endImage
  !insertmacro scale $0 428
  !insertmacro scale $1 56
  System::Call 'user32::CreateWindowEx(i 0, w "STATIC", w "", i 0x5000000E, i r0, i r1, i R0, i R1, p $pageDialog, p 0, p 0, p 0) p .r3'
  SendMessage $3 0x172 0 $2
FunctionEnd

# The box and its text are one image. Thus they have the same vertical center.
!macro drawCheckboxState state checkedFill uncheckedFill
  !insertmacro scale $R2 20
  !insertmacro scale $R3 6
  !insertmacro beginImage $R0 $R1 ${ARGB_BLACK}
  ${if} $openWhenReady == 1
    !insertmacro drawRoundedRectangle $R3 $R2 $R2 4 ${checkedFill} ${checkedFill}
    # The pen widths are the bits of the floating-point numbers 2, 3, and 4.
    StrCpy $6 0x40000000
    ${if} $dpi >= 192
      StrCpy $6 0x40800000
    ${elseif} $dpi >= 144
      StrCpy $6 0x40400000
    ${endIf}
    System::Call 'gdiplus::GdipCreatePen1(i ${ARGB_BLACK}, i r6, i 2, *p .r5)'
    !insertmacro drawLine 5 16 8 19
    !insertmacro drawLine 8 19 14 12
    System::Call 'gdiplus::GdipDeletePen(p r5)'
  ${else}
    !insertmacro drawRoundedRectangle $R3 $R2 $R2 4 ${uncheckedFill} ${ARGB_CONTROL_BORDER}
  ${endIf}
  !insertmacro endShapes
  !insertmacro scale $R2 30
  !insertmacro drawText $R2 $R0 $R1 0xFFFFFF 0x24 "Open when ready"
  !insertmacro endImage
  !insertmacro storeStateImage $openCheckbox ${state}
!macroend

Function drawOpenCheckbox
  !insertmacro scale $R0 180
  !insertmacro scale $R1 32
  !insertmacro drawCheckboxState "normal" ${ARGB_WHITE} ${ARGB_CONTROL}
  !insertmacro drawCheckboxState "hover" ${ARGB_WHITE_HOVER} ${ARGB_CONTROL_HOVER}
  !insertmacro drawCheckboxState "pressed" ${ARGB_WHITE_PRESSED} ${ARGB_CONTROL_PRESSED}
  Call updateButtons
FunctionEnd

Function toggleOpenWhenReady
  Pop $0
  SendMessage $openCheckbox ${BM_GETCHECK} 0 0 $openWhenReady
  Call drawOpenCheckbox
FunctionEnd

# The control below the pointer is in $R8. A button with the keyboard focus has the hover image.
!macro updateButton button
  StrCpy $3 "normal"
  SendMessage ${button} ${BM_GETSTATE} 0 0 $0
  IntOp $1 $0 & 4
  IntOp $2 $0 & 8
  ${if} $1 <> 0
    StrCpy $3 "pressed"
  ${elseif} $R8 = ${button}
    StrCpy $3 "hover"
  ${elseif} $2 <> 0
    # Windows hides the focus until the user presses a key.
    SendMessage ${button} 0x129 0 0 $1
    IntOp $1 $1 & 1
    ${if} $1 = 0
      StrCpy $3 "hover"
    ${endIf}
  ${endIf}
  System::Call 'user32::GetPropW(p ${button}, w r3) p .r0'
  SendMessage ${button} 0xF6 0 0 $1
  ${if} $0 <> $1
    SendMessage ${button} 0xF7 0 $0
  ${endIf}
!macroend

# NSIS does not report pointer movement. Thus a timer calls this function.
Function updateButtons
  System::Call '*(i 0, i 0) p .r0'
  System::Call 'user32::GetCursorPos(p r0)'
  System::Call '*$0(i .r1, i .r2)'
  System::Free $0
  System::Call 'user32::WindowFromPoint(i r1, i r2) p .R8'
  !insertmacro updateButton $changeButton
  !insertmacro updateButton $openCheckbox
  !insertmacro updateButton $installButton
  !insertmacro updateButton $minimizeButton
  !insertmacro updateButton $closeButton
FunctionEnd

# The uninstaller deletes the full installation folder. Thus the app must have its own folder.
Function changeFolder
  Pop $0
  nsDialogs::SelectFolderDialog "Install location" "$INSTDIR"
  Pop $0
  ${if} $0 == error
    Return
  ${endIf}
  StrCpy $1 $0 1 -1
  ${if} $1 == "\"
    StrCpy $0 $0 -1
  ${endIf}
  StrLen $1 "\${APP_FILENAME}"
  StrCpy $2 $0 "" -$1
  ${if} $2 != "\${APP_FILENAME}"
    StrCpy $0 "$0\${APP_FILENAME}"
  ${endIf}
  StrCpy $INSTDIR $0
  SendMessage $pathLabel ${WM_SETTEXT} 0 "STR:$INSTDIR"
  Call updateSpaceLabel
FunctionEnd

!macro formatSize output megabytes
  ${if} ${megabytes} >= 1024
    IntOp $1 ${megabytes} * 10
    IntOp $1 $1 / 1024
    IntOp $2 $1 % 10
    IntOp $1 $1 / 10
    StrCpy ${output} "$1.$2 GB"
  ${else}
    StrCpy ${output} "${megabytes} MB"
  ${endIf}
!macroend

Function updateSpaceLabel
  !insertmacro formatSize $3 ${REQUIRED_MEGABYTES}
  StrCpy $3 "Space required: $3"
  ${GetRoot} "$INSTDIR" $0
  ClearErrors
  ${DriveSpace} "$0\" "/D=F /S=M" $availableMegabytes
  ${if} ${Errors}
    StrCpy $availableMegabytes ""
  ${else}
    !insertmacro formatSize $4 $availableMegabytes
    StrCpy $3 "$3     Space available: $4"
  ${endIf}
  SendMessage $spaceLabel ${WM_SETTEXT} 0 "STR:$3"
FunctionEnd

Function minimizeWindow
  Pop $0
  ShowWindow $HWNDPARENT ${SW_MINIMIZE}
FunctionEnd

Function closeWindow
  Pop $0
  SendMessage $HWNDPARENT ${WM_COMMAND} 2 0
FunctionEnd

# Windows moves the window as if the user holds the title bar.
Function moveWindow
  Pop $0
  System::Call 'user32::ReleaseCapture()'
  SendMessage $HWNDPARENT 0xA1 2 0
FunctionEnd

Function startInstallation
  Pop $0
  Call updateSpaceLabel
  ${if} $availableMegabytes != ""
  ${andIf} $availableMegabytes < ${REQUIRED_MEGABYTES}
    MessageBox MB_OK|MB_ICONEXCLAMATION "There is not enough free space for ${PRODUCT_NAME}. Select a different folder."
    Return
  ${endIf}
  SendMessage $HWNDPARENT ${WM_COMMAND} 1 0
FunctionEnd

Function showStartPage
  Call hideDefaultControls
  nsDialogs::Create 1018
  Pop $pageDialog
  SetCtlColors $pageDialog "" ${COLOR_BACKGROUND}

  !insertmacro scale $0 468
  !insertmacro scale $1 40
  nsDialogs::CreateControl STATIC 0x50000100 0 0 0 $0 $1 ""
  Pop $9
  SetCtlColors $9 "" ${COLOR_BACKGROUND}
  ${NSD_OnClick} $9 moveWindow

  !insertmacro createHeader "Install ${PRODUCT_NAME}?"
  !insertmacro createLabel $9 32 170 368 20 "Install location" $textFont ${COLOR_SECONDARY_TEXT}
  !insertmacro createLabel $pathLabel 32 194 368 20 "$INSTDIR" $textFont ${COLOR_TEXT}
  !insertmacro createLabel $spaceLabel 32 222 496 20 "" $textFont ${COLOR_SECONDARY_TEXT}
  Call updateSpaceLabel

  !insertmacro createPushButton $changeButton 416 188 112 32 "Change"
  !insertmacro drawPushButton $changeButton "normal" "Change" ${ARGB_CONTROL} ${ARGB_CONTROL_BORDER} 0xFFFFFF
  !insertmacro drawPushButton $changeButton "hover" "Change" ${ARGB_CONTROL_HOVER} ${ARGB_CONTROL_BORDER} 0xFFFFFF
  !insertmacro drawPushButton $changeButton "pressed" "Change" ${ARGB_CONTROL_PRESSED} ${ARGB_CONTROL_BORDER} 0xFFFFFF
  ${NSD_OnClick} $changeButton changeFolder

  # The style is a check box that has the shape of a push button.
  !insertmacro createButton $openCheckbox 0x50011083 32 300 180 32 "Open when ready"
  SendMessage $openCheckbox ${BM_SETCHECK} $openWhenReady 0
  ${NSD_OnClick} $openCheckbox toggleOpenWhenReady

  !insertmacro createPushButton $installButton 416 300 112 32 "Install"
  !insertmacro drawPushButton $installButton "normal" "Install" ${ARGB_WHITE} ${ARGB_WHITE} 0x000000
  !insertmacro drawPushButton $installButton "hover" "Install" ${ARGB_WHITE_HOVER} ${ARGB_WHITE_HOVER} 0x000000
  !insertmacro drawPushButton $installButton "pressed" "Install" ${ARGB_WHITE_PRESSED} ${ARGB_WHITE_PRESSED} 0x000000
  ${NSD_OnClick} $installButton startInstallation
  ${NSD_SetFocus} $installButton

  !insertmacro createWindowButton $minimizeButton 468 "Minimize" 16 16 ${ARGB_CONTROL_HOVER} ${ARGB_CONTROL_PRESSED} minimizeWindow
  !insertmacro createWindowButton $closeButton 514 "Close" 11 21 ${ARGB_CLOSE_HOVER} ${ARGB_CLOSE_PRESSED} closeWindow

  Call drawOpenCheckbox
  ${NSD_CreateTimer} updateButtons 15
  nsDialogs::Show
FunctionEnd

Function showProgressPage
  Call hideDefaultControls
  FindWindow $pageDialog "#32770" "" $HWNDPARENT
  !insertmacro scale $2 ${WINDOW_WIDTH}
  !insertmacro scale $3 ${WINDOW_HEIGHT}
  System::Call 'user32::MoveWindow(p $pageDialog, i 0, i 0, i r2, i r3, i 1)'
  SetCtlColors $pageDialog "" ${COLOR_BACKGROUND}

  # Hide all default controls of the page, then show only the progress bar.
  StrCpy $0 0
  ${Do}
    System::Call 'user32::FindWindowEx(p $pageDialog, p r0, p 0, p 0) p .r0'
    ${if} $0 = 0
      ${ExitDo}
    ${endIf}
    ShowWindow $0 ${SW_HIDE}
  ${Loop}

  !insertmacro createHeader "Installing ${PRODUCT_NAME}"

  GetDlgItem $4 $pageDialog 1004
  !insertmacro scale $0 32
  !insertmacro scale $1 313
  !insertmacro scale $2 496
  !insertmacro scale $3 6
  # An empty theme lets the progress bar use custom colors.
  System::Call 'uxtheme::SetWindowTheme(p r4, w " ", w " ")'
  System::Call 'user32::GetWindowLong(p r4, i -20) i .r5'
  IntOp $5 $5 & 0xFFFDFCFF
  System::Call 'user32::SetWindowLong(p r4, i -20, i r5)'
  System::Call 'user32::SetWindowPos(p r4, p 0, i r0, i r1, i r2, i r3, i 0x24)'
  SendMessage $4 0x409 0 0xFFFFFF
  SendMessage $4 0x2001 0 0x333333
  ShowWindow $4 ${SW_SHOW}
FunctionEnd
