@echo off
chcp 65001 >nul
setlocal

net session >nul 2>&1
if %errorlevel% neq 0 (
    echo [ОШИБКА] Запустите правой кнопкой мыши - "Запуск от имени администратора"!
    pause
    exit /b 1
)

set "APP_DIR=C:\Tools\immich-recompress"
set "TOOLS_DIR=%APP_DIR%\tools"
set "GH=https://github.com"

echo ========================================================
echo  Установка Immich Recompress (Fork: AMD AMF + Waitress)
echo ========================================================
echo.

echo [1/5] Устанавливаем Git, Python, Node.js, pnpm, HandBrakeCLI и FFmpeg...
for %%P in (
    Git.Git
    Python.Python.3.12
    OpenJS.NodeJS.LTS
    pnpm.pnpm
    HandBrake.HandBrake.CLI
    Gyan.FFmpeg
) do (
    winget install --id %%P -e --source winget --silent --accept-package-agreements --accept-source-agreements
)

for /f "tokens=2*" %%A in ('reg query "HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Environment" /v Path 2^>nul') do set "SYS_PATH=%%B"
for /f "tokens=2*" %%A in ('reg query "HKCU\Environment" /v Path 2^>nul') do set "USR_PATH=%%B"
set "PATH=%SYS_PATH%;%USR_PATH%;%TOOLS_DIR%"

echo [2/5] Скачиваем ваш репозиторий Immich Recompress...
if not exist "%APP_DIR%\package.json" (
    mkdir "C:\Tools" 2>nul
    git clone -b development "%GH%/MrSmaZz/immich-recompress.git" "%APP_DIR%"
    if not exist "%APP_DIR%\package.json" (
        echo [ОШИБКА] Не удалось склонировать репозиторий с GitHub.
        pause
        exit /b 1
    )
)

echo [3/5] Скачиваем и распаковываем libjxl (cjxl + djxl) в %TOOLS_DIR%...
mkdir "%TOOLS_DIR%" 2>nul
for /f "delims=" %%T in ('powershell -NoProfile -Command "(curl.exe -sI '%GH%/libjxl/libjxl/releases/latest' | Select-String '^location:').ToString().Split('/')[-1].Trim()"') do set "JXL_VER=%%T"
if "%JXL_VER%"=="" (
    echo [ОШИБКА] Не удалось получить версию libjxl с GitHub.
    pause
    exit /b 1
)

curl -fsSL "%GH%/libjxl/libjxl/releases/download/%JXL_VER%/jxl-x64-windows.zip" -o "%TEMP%\libjxl.zip" || (
    echo [ОШИБКА] Скачивание libjxl не удалось.
    pause
    exit /b 1
)

rmdir /s /q "%TEMP%\jxl_u" >nul 2>&1
mkdir "%TEMP%\jxl_u" 2>nul
powershell -NoProfile -Command "$s = New-Object -ComObject Shell.Application; $s.NameSpace('%TEMP%\jxl_u').CopyHere($s.NameSpace('%TEMP%\libjxl.zip').Items(), 16); $t = 0; while (-not (Get-ChildItem '%TEMP%\jxl_u' -Recurse -Filter 'cjxl.exe' -ErrorAction SilentlyContinue) -and $t -lt 120) { Start-Sleep -Milliseconds 250; $t++ }"

for /r "%TEMP%\jxl_u" %%F in (*.exe *.dll) do copy /y "%%F" "%TOOLS_DIR%\" >nul
del /f /q "%TEMP%\libjxl.zip" >nul 2>&1
rmdir /s /q "%TEMP%\jxl_u" >nul 2>&1

if not exist "%TOOLS_DIR%\cjxl.exe" (
    echo [ОШИБКА] cjxl.exe не появился в %TOOLS_DIR%.
    pause
    exit /b 1
)

powershell -NoProfile -Command ^
  "$p = [Environment]::GetEnvironmentVariable('Path', 'Machine'); " ^
  "if ($p -notlike '*%TOOLS_DIR%*') { [Environment]::SetEnvironmentVariable('Path', $p + ';%TOOLS_DIR%', 'Machine') }"

echo [4/5] Настраиваем Python и собираем интерфейс...
cd /d "%APP_DIR%"
mkdir "C:\tmp\immich_recompress_ui" 2>nul
mkdir "C:\tmp\immich_recompress_backup" 2>nul

if not exist ".venv" python -m venv .venv
call .venv\Scripts\python -m pip install --upgrade pip -q
call .venv\Scripts\pip install -r requirements.txt

if not exist ".env" (
    if exist ".env.example" copy ".env.example" ".env" >nul
)

set "CI=true"
call pnpm run install:frontend
call pnpm run build:frontend < nul

echo [5/5] Создаём ярлык запуска start.bat...
(
echo @echo off
echo cd /d "%APP_DIR%"
echo start "Immich Recompress" /min .venv\Scripts\python.exe -u backend\server.py
echo timeout /t 3 /nobreak ^>nul
echo start "" http://127.0.0.1:5050
) > "%APP_DIR%\start.bat"

echo.
echo ========================================================
echo  Готово! Установка полностью завершена.
echo  1. Откройте файл: %APP_DIR%\.env
echo  2. Укажите IMMICH_URL=http://192.168.2.70:2283 и IMMICH_API_KEY=ключ1,ключ2
echo  3. Запускайте программу двойным кликом по %APP_DIR%\start.bat
echo ========================================================
pause
