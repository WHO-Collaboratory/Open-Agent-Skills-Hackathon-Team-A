@echo off
rem Windows: link .claude\skills to .agents\skills so that Claude Code reads
rem the same skills as the other tools. Run once after cloning, by
rem double-clicking this file or running setup.cmd in a terminal.
rem It makes a directory junction, which needs neither administrator rights
rem nor Developer Mode.
cd /d "%~dp0"

if not exist ".agents\skills" mkdir ".agents\skills"
if not exist ".claude" mkdir ".claude"

if exist ".claude\skills" (
  echo .claude\skills already exists, nothing to do.
) else (
  mklink /J ".claude\skills" ".agents\skills"
)

pause
