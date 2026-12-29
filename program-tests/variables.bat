@echo off
call maze
set steps=0
call :walk 2
set "path=C:\maze"
exit /b 0

:walk
set /a steps+=%1
call maze move
goto :eof
