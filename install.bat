@echo off
:: 현재 폴더로 이동
cd /d "%~dp0"

:: 권한 우회 옵션(-ExecutionPolicy Bypass)을 줘서 스크립트 실행
powershell -NoProfile -ExecutionPolicy Bypass -File "ui.ps1"