@echo off
setlocal
set "APP_HOME=%~dp0"
set "GRADLE_VERSION=8.11.1"
if "%GRADLE_USER_HOME%"=="" set "GRADLE_USER_HOME=%USERPROFILE%\.gradle"
set "GRADLE_INSTALL_ROOT=%GRADLE_USER_HOME%\mind-orbit"
set "GRADLE_HOME=%GRADLE_INSTALL_ROOT%\gradle-%GRADLE_VERSION%"
if not exist "%GRADLE_HOME%\bin\gradle.bat" (
  if not exist "%GRADLE_INSTALL_ROOT%" mkdir "%GRADLE_INSTALL_ROOT%"
  set "ARCHIVE=%GRADLE_INSTALL_ROOT%\gradle-%GRADLE_VERSION%-bin.zip"
  powershell -NoProfile -ExecutionPolicy Bypass -Command "Invoke-WebRequest -UseBasicParsing 'https://services.gradle.org/distributions/gradle-%GRADLE_VERSION%-bin.zip' -OutFile '%GRADLE_INSTALL_ROOT%\gradle-%GRADLE_VERSION%-bin.zip'; Expand-Archive -Force '%GRADLE_INSTALL_ROOT%\gradle-%GRADLE_VERSION%-bin.zip' '%GRADLE_INSTALL_ROOT%'; Remove-Item '%GRADLE_INSTALL_ROOT%\gradle-%GRADLE_VERSION%-bin.zip' -Force"
  if errorlevel 1 exit /b 1
)
call "%GRADLE_HOME%\bin\gradle.bat" -p "%APP_HOME%" %*
exit /b %ERRORLEVEL%
