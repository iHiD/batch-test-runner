@echo off
call maze
call maze move
call :inner
if ==x echo hi
echo after
set /a x=1/0
exit /b 0
:inner
nosuch
goto :eof
