@echo off
:: call interop.bat exec_interop <function> <line> [arguments]
::   sends one call and leaves the reply's value in INTEROP_REPLY.
:: call interop.bat number_lines <library>
::   runs a copy of main.bat in which each call to the library carries its line.
if not "%~1"=="exec_interop" goto %~1
if not defined INTEROP_CALLS goto no_pipes
if not defined INTEROP_REPLIES goto no_pipes
setlocal enabledelayedexpansion
set "message=%~2	%~3"
if not "%~4"=="" call :add_arguments %*
:: echo ends a line with a carriage return, so the line feed comes from a file.
:: Opening a pipe makes cmd under Wine print "Invalid function", which 2>nul hides.
(<nul set /p "=!message!">"%INTEROP_CALLS%" & type "%~dp0interop.lf">"%INTEROP_CALLS%") 2>nul
set "reply="
set /p "reply="<"%INTEROP_REPLIES%"
for /f "tokens=1,* delims=	" %%a in ("!reply!") do (
  set "status=%%a"
  set "value=%%b"
)
if "!status!"=="done" exit 0
if not "!status!"=="ok" exit 1
endlocal & set "INTEROP_REPLY=%value%"
exit /b 0

:add_arguments
if "%~4"=="" exit /b 0
set "message=!message!	%~4"
shift
goto add_arguments

:no_pipes
echo INTEROP_CALLS and INTEROP_REPLIES must hold the paths of the two pipes 1>&2
exit 1

:: cmd gives a batch file no way to learn the line it was called from.
:: So on line 7, "call maze move" becomes "call maze @7 move" in the copy.
:number_lines
if defined INTEROP_NUMBERED exit /b 0
set "INTEROP_NUMBERED=1"
call "%~f0" exec_interop program_started 0
setlocal disabledelayedexpansion
(type main.bat & echo(& echo :INTEROP_END)>interop.main.txt
call :copy_lines %2 <interop.main.txt >interop.main.bat
endlocal
call interop.main.bat
exit %errorlevel%

:copy_lines
set "number=0"
:next_line
set "text="
set /p "text="
set /a number+=1
setlocal enabledelayedexpansion
if "!text!"==":INTEROP_END" exit /b 0
if defined text set "text=!text:call %~1 =call %~1 @%number% !"
if defined text set "text=!text:call %~1.bat =call %~1.bat @%number% !"
echo(!text!
endlocal
goto next_line
