@echo off
call maze
for /l %%i in (1,1,2) do call maze turn_left
for /l %%i in (1,1,3) do set /a n+=1
exit /b 0
