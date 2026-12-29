@echo off
call maze
echo before
call :say hi
<nul set /p "=no new line"
call maze move
echo to a file>out.txt
exit /b 0
:say
echo said %1
goto :eof
