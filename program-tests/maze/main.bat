@echo off
call maze

call maze move
call maze can_move
if not errorlevel 1 (
  call maze turn_left
) else (
  call maze turn_right
)
echo finished
exit /b 3
