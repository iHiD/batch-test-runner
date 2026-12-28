@echo off
call maze
set n=0
:loop
set /a n+=1
if %n% lss 6000 goto loop
echo done %n%
