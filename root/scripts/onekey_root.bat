@echo off
chcp 65001 >/dev/null
setlocal DisableDelayedExpansion
rem ============================================================
rem  GhostLock-MT6983T 一键提权修复脚本（启动器）
rem  adb 查找顺序：第 1 个参数 > ADB 环境变量 > 内置默认路径 > PATH
rem  用法示例：
rem    onekey_root.bat "D:\tools\platform-tools\adb.exe"
rem    或把 adb.exe 直接拖到本 bat 上
rem ============================================================
rem ==== 默认 adb.exe 路径：仅当未传参数且未设置 ADB 环境变量时使用 ====
set "ADB_DEFAULT=D:\搞机\搞机工具箱11.0.1\adb.exe"
rem =========================================================

if not "%~1"=="" (
  set "ADB_REQUESTED=%~1"
) else if defined ADB (
  set "ADB_REQUESTED=%ADB%"
) else (
  set "ADB_REQUESTED=%ADB_DEFAULT%"
)

set "ADB="
if exist "%ADB_REQUESTED%" set "ADB=%ADB_REQUESTED%"

if not defined ADB (
  for /f "delims=" %%I in ('where.exe adb 2^>nul') do (
    if not defined ADB set "ADB=%%I"
  )
)

if not defined ADB (
  echo [!] 未找到 adb.exe
  echo     指定路径：%ADB_REQUESTED%
  echo     或把 adb.exe 加入 PATH，或修改本文件顶部 ADB_DEFAULT
  echo     也可直接运行：onekey_root.bat "完整路径\adb.exe"
  pause
  exit /b 1
)

if /i not "%ADB%"=="%ADB_REQUESTED%" (
  echo [!] 指定 adb 路径不存在，已回退到 PATH 中的 adb
  echo     %ADB%
)

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0onekey_root.ps1" -Adb "%ADB%"
set "RC=%ERRORLEVEL%"
pause
exit /b %RC%
