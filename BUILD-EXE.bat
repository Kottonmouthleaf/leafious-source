@echo off
title Leafious - Build Windows app
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tool\build-windows.ps1"
