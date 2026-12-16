@echo off
setlocal
pushd "%~dp0"

set "VIVADO_TMP=%~dp0build_vivado\tmp"
if not exist "%VIVADO_TMP%" mkdir "%VIVADO_TMP%"
set "TEMP=%VIVADO_TMP%"
set "TMP=%VIVADO_TMP%"
set "VIVADO_APPDATA=%~dp0build_vivado\appdata"
if not exist "%VIVADO_APPDATA%" mkdir "%VIVADO_APPDATA%"
set "APPDATA=%VIVADO_APPDATA%"
set "LOCALAPPDATA=%VIVADO_APPDATA%"
set "XILINX_LOCAL_USER_DATA=no"

set "VIVADO_CMD="
for /f "delims=" %%I in ('where vivado.bat 2^>nul') do (
    set "VIVADO_CMD=%%I"
    goto :found
)

if defined XILINX_VIVADO (
    if exist "%XILINX_VIVADO%\bin\vivado.bat" (
        set "VIVADO_CMD=%XILINX_VIVADO%\bin\vivado.bat"
        goto :found
    )
    if exist "%XILINX_VIVADO%\bin\unwrapped\vivado.bat" (
        set "VIVADO_CMD=%XILINX_VIVADO%\bin\unwrapped\vivado.bat"
        goto :found
    )
)

for %%P in (
    "D:\Vivado_2022_2\bin\vivado.bat"
    "D:\Vivado_2022_2\bin\unwrapped\vivado.bat"
) do (
    if exist "%%~fP" (
        set "VIVADO_CMD=%%~fP"
        goto :found
    )
)

for %%R in (
    "D:\Vivado_2022_2\Vivado"
    "D:\Vivado_2022_2"
    "D:\Xilinx\Vivado"
    "D:\AMD\Vivado"
    "D:\Vivado"
    "D:\progs\Xilinx\Vivado"
    "D:\progs\Vivado"
    "C:\Xilinx\Vivado"
    "C:\AMD\Vivado"
) do (
    for /d %%V in ("%%~R\*") do (
        if exist "%%~fV\bin\vivado.bat" (
            set "VIVADO_CMD=%%~fV\bin\vivado.bat"
            goto :found
        )
        if exist "%%~fV\bin\unwrapped\vivado.bat" (
            set "VIVADO_CMD=%%~fV\bin\unwrapped\vivado.bat"
            goto :found
        )
    )
)

echo ERROR: Vivado was not found.
echo Unpack/install Vivado 2022.2 into D:\Vivado_2022_2 (ASCII path, no spaces)
echo or set XILINX_VIVADO to your Vivado installation directory.
popd
exit /b 1

:found
echo Using: "%VIVADO_CMD%"
echo TEMP/TMP: "%VIVADO_TMP%"
if "%~1"=="" (
    call "%VIVADO_CMD%" -mode batch -source "%~dp0program_fpga.tcl" -journal "%~dp0build_vivado\program_fpga.jou" -log "%~dp0build_vivado\program_fpga.log"
) else (
    call "%VIVADO_CMD%" -mode batch -source "%~dp0program_fpga.tcl" -journal "%~dp0build_vivado\program_fpga.jou" -log "%~dp0build_vivado\program_fpga.log" -tclargs %*
)
set "PROG_EXIT=%ERRORLEVEL%"
if not "%PROG_EXIT%"=="0" (
    echo.
    echo FPGA programming failed. Review the messages above and build_vivado\program_fpga.log.
    popd
    exit /b %PROG_EXIT%
)

echo.
echo FPGA programming completed successfully.
popd
exit /b 0
