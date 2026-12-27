@echo off
if "%~1"=="" (
  call "%~dp0interop.bat" number_lines maze
  exit /b 0
)
setlocal
set "INTEROP_FUNCTION=%~1"
if "%INTEROP_FUNCTION:~0,1%"=="@" (
  set "INTEROP_LINE=%INTEROP_FUNCTION:~1%"
  shift
) else set "INTEROP_LINE=0"
goto %~1

:: Moves the character one cell forward.
:move
call "%~dp0interop.bat" exec_interop move %INTEROP_LINE%
exit /b 0

:: Turns the character 90 degrees to its left.
:turn_left
call "%~dp0interop.bat" exec_interop turn_left %INTEROP_LINE%
exit /b 0

:: Turns the character 90 degrees to its right.
:turn_right
call "%~dp0interop.bat" exec_interop turn_right %INTEROP_LINE%
exit /b 0

:: Says whether the cell ahead of the character is free.
:can_move
call "%~dp0interop.bat" exec_interop can_move %INTEROP_LINE%
if "%INTEROP_REPLY%"=="true" (exit /b 0) else (exit /b 1)

:: Says whether the cell to the character's left is free.
:can_turn_left
call "%~dp0interop.bat" exec_interop can_turn_left %INTEROP_LINE%
if "%INTEROP_REPLY%"=="true" (exit /b 0) else (exit /b 1)

:: Says whether the cell to the character's right is free.
:can_turn_right
call "%~dp0interop.bat" exec_interop can_turn_right %INTEROP_LINE%
if "%INTEROP_REPLY%"=="true" (exit /b 0) else (exit /b 1)
