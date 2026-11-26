@echo off
setlocal
rem One-click update for Merchant's Hand. Double-click this file (or a desktop shortcut to it).
rem It pulls the latest merged version from GitHub into this addon folder. It never touches
rem other addons or your saved settings (those live in WTF\, not here).
title Merchant's Hand update
cd /d "%~dp0"

where git >nul 2>nul
if errorlevel 1 (
  echo Git for Windows is not installed. Get it from https://git-scm.com/download/win
  goto done
)

for /f "delims=" %%h in ('git rev-parse HEAD 2^>nul') do set "BEFORE=%%h"
for /f "delims=" %%t in ('git hash-object MerchantsHand.toc 2^>nul') do set "TOC_BEFORE=%%t"

echo Updating Merchant's Hand...
git pull --ff-only
if errorlevel 1 (
  echo.
  echo Update failed. Nothing was changed. Copy the text above into the project thread.
  goto done
)

for /f "delims=" %%h in ('git rev-parse HEAD') do set "AFTER=%%h"
for /f "delims=" %%t in ('git hash-object MerchantsHand.toc') do set "TOC_AFTER=%%t"

echo.
if "%BEFORE%"=="%AFTER%" (
  echo Already up to date.
  goto done
)
echo Changes since your last update:
git log --oneline --no-decorate %BEFORE%..%AFTER%
echo.
if not "%TOC_BEFORE%"=="%TOC_AFTER%" (
  echo The addon's file list changed: fully exit and restart WoW.
) else (
  echo Type /reload in game to load the new version.
)

:done
echo.
pause
