@echo off
setlocal
cd /d "%~dp0"
set "REPOSITORY_URL=https://github.com/my-androin-project/MA.git"

where git >nul 2>nul
if errorlevel 1 (
  echo Git was not found. Install Git for Windows first.
  exit /b 1
)

if not exist ".git" (
  git init -b main
  if errorlevel 1 exit /b 1
)

set "CURRENT_REMOTE="
for /f "delims=" %%U in ('git remote get-url origin 2^>nul') do set "CURRENT_REMOTE=%%U"
if defined CURRENT_REMOTE (
  if /I not "%CURRENT_REMOTE%"=="%REPOSITORY_URL%" (
    git remote remove origin
    if errorlevel 1 exit /b 1
    git checkout --orphan ma-root
    if errorlevel 1 exit /b 1
    git rm -r --cached . >nul 2>nul
    git branch -D main >nul 2>nul
    git branch -M main
    if errorlevel 1 exit /b 1
    git reflog expire --expire=now --all
    git gc --prune=now
    if errorlevel 1 exit /b 1
    git remote add origin "%REPOSITORY_URL%"
  )
) else (
  git remote add origin "%REPOSITORY_URL%"
)
if errorlevel 1 exit /b 1

for /f "delims=" %%B in ('git branch --show-current') do set "BRANCH=%%B"
if not "%BRANCH%"=="main" (
  git branch -M main
  if errorlevel 1 exit /b 1
)

set "FORCE_PUSH="
set "HAS_AGENT_HISTORY="
for /f "delims=" %%H in ('git log --all --oneline -- AGENTS.md 2^>nul') do set "HAS_AGENT_HISTORY=1"
if defined HAS_AGENT_HISTORY (
  git checkout --orphan ma-clean-root
  if errorlevel 1 exit /b 1
  git rm -r --cached . >nul 2>nul
  git branch -D main >nul 2>nul
  git branch -M main
  if errorlevel 1 exit /b 1
  for /f "delims=" %%T in ('git tag -l') do git tag -d %%T >nul
  git reflog expire --expire=now --all
  git gc --prune=now
  if errorlevel 1 exit /b 1
  set "FORCE_PUSH=1"
)

set "REMOTE_HEAD="
git ls-remote --heads origin main > "%TEMP%\ma-remote-head.txt"
if errorlevel 1 (
  del "%TEMP%\ma-remote-head.txt"
  echo Could not access the private GitHub repository %REPOSITORY_URL%.
  exit /b 1
)
for /f "tokens=1" %%R in (%TEMP%\ma-remote-head.txt) do set "REMOTE_HEAD=%%R"
del "%TEMP%\ma-remote-head.txt"

git rev-parse --verify HEAD >nul 2>nul
if not errorlevel 1 (
  if defined REMOTE_HEAD (
    git fetch origin main
    if errorlevel 1 exit /b 1
    git merge-base --is-ancestor origin/main HEAD
    if errorlevel 1 (
      echo Local main does not include the target repository's main branch.
      echo Resolve this history difference before publishing.
      exit /b 1
    )
  )
)

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts/bump-release-version.ps1"
if errorlevel 1 exit /b 1
powershell -NoProfile -Command "$m = [regex]::Match([IO.File]::ReadAllText('app/build.gradle'), '(?m)^[ ]*versionName[ ]+''([^'']+)'''); if ($m.Success) { $m.Groups[1].Value } else { exit 1 }" > "%TEMP%\series-ticker-version.txt"
if errorlevel 1 exit /b 1
set /p "APP_VERSION="<"%TEMP%\series-ticker-version.txt"
del "%TEMP%\series-ticker-version.txt"
if not defined APP_VERSION (
  echo Could not read the new app version.
  exit /b 1
)

set /p "COMMIT_MESSAGE=Commit message (press Enter for Release v%APP_VERSION%): "
if not defined COMMIT_MESSAGE set "COMMIT_MESSAGE=Release v%APP_VERSION%"

git add -A
if errorlevel 1 exit /b 1
git update-index --force-remove AGENTS.md >nul 2>nul
if not exist ".git\info" mkdir ".git\info"
findstr /x /c:"/AGENTS.md" ".git\info\exclude" >nul 2>nul
if errorlevel 1 echo /AGENTS.md>>".git\info\exclude"
git commit -m "%COMMIT_MESSAGE%"
if errorlevel 1 exit /b 1
if defined FORCE_PUSH (
  git push --force-with-lease -u origin main
  if errorlevel 1 exit /b 1
  git reflog expire --expire=now --all
  git gc --prune=now
) else (
  git push -u origin main
)
if errorlevel 1 exit /b 1

echo.
echo Pushed to the private MA repository. GitHub Actions will build the APK.
echo Download page: https://github.com/my-androin-project/MA/releases
pause
endlocal
