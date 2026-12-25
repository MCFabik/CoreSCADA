@echo off
setlocal
for /f "tokens=2 delims=:." %%x in ('chcp') do set _codepage=%%x
chcp 65001>nul
cd C:\Users\Fabia\Desktop\CoreSCADA\run
C:\Users\Fabia\.jdks\temurin-21.0.10\bin\java.exe @C:\Users\Fabia\Desktop\CoreSCADA\build\moddev\clientRunClasspath.txt @C:\Users\Fabia\Desktop\CoreSCADA\build\moddev\clientRunVmArgs.txt -Dfml.modFolders=corescada%%%%C:\Users\Fabia\Desktop\CoreSCADA\build\classes\java\main;corescada%%%%C:\Users\Fabia\Desktop\CoreSCADA\build\resources\main net.neoforged.devlaunch.Main @C:\Users\Fabia\Desktop\CoreSCADA\build\moddev\clientRunProgramArgs.txt
if not ERRORLEVEL 0 (  echo Minecraft failed with exit code %ERRORLEVEL%  pause)
chcp %_codepage%>nul
endlocal