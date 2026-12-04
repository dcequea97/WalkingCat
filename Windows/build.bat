@echo off
rem Builds DesktopCat.exe next to this script, using the C# compiler that ships
rem with Windows (nothing to install), and copies the sprite frames in.
cd /d "%~dp0"

set CSC=%WINDIR%\Microsoft.NET\Framework64\v4.0.30319\csc.exe
if not exist "%CSC%" set CSC=%WINDIR%\Microsoft.NET\Framework\v4.0.30319\csc.exe

"%CSC%" /nologo /target:winexe /optimize+ /out:DesktopCat.exe ^
    /r:System.dll /r:System.Core.dll /r:System.Drawing.dll /r:System.Windows.Forms.dll ^
    /win32manifest:app.manifest DesktopCat.cs
if errorlevel 1 exit /b 1

xcopy /y /i /q /e "..\Walking Cat\Resources\Frames" "Frames\" >nul
echo built DesktopCat.exe
