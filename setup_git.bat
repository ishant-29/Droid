@echo off
REM Run this once on your own machine to initialize git cleanly.
REM (A git repo could not be created from the sandbox because of the
REM  mounted-drive filesystem, which left a broken .git folder.)

echo Removing any broken .git folder...
if exist ".git" rmdir /s /q ".git"

echo Initializing fresh repository...
git init
git config user.name "Ishant Bishnoi"
git config user.email "bishnoiishu00@gmail.com"

echo Adding build output to ignore...
findstr /c:"/build/" .gitignore >nul 2>&1 || echo /build/>> .gitignore

git add -A
git commit -m "Initial commit: LocalShare P2P file sharing"

echo.
echo Done. Run "git log --oneline" to verify.
pause
