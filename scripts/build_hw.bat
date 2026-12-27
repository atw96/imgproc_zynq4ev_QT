@echo off
setlocal
cd /d "%~dp0\.."
for /f "usebackq delims=" %%i in (`py -3 scripts\load_env.py vivado`) do set VIVADO_ROOT=%%i
if "%VIVADO_ROOT%"=="" if exist "C:\Xilinx\Vivado\2020.1\bin\vivado.bat" set VIVADO_ROOT=C:\Xilinx\Vivado\2020.1
if "%VIVADO_ROOT%"=="" if exist "D:\Xilinx\Vivado\2020.1\bin\vivado.bat" set VIVADO_ROOT=D:\Xilinx\Vivado\2020.1
if not exist "%VIVADO_ROOT%\bin\vivado.bat" (
  echo ERROR: Vivado not found at %VIVADO_ROOT%
  exit /b 1
)
call "%VIVADO_ROOT%\settings64.bat"
if not exist reports\P0 mkdir reports\P0
if not exist reports\P1 mkdir reports\P1
echo INFO: create project
pushd files
call "%VIVADO_ROOT%\bin\vivado.bat" -mode batch -source create_project_ov5640.tcl -log ..\reports\P1\create_project.log -journal ..\reports\P1\create_project.jou
if errorlevel 1 exit /b 1
popd
echo INFO: OSD simulation
call "%VIVADO_ROOT%\bin\vivado.bat" -mode batch -source sim\osd\run_sim.tcl -log reports\P1\osd_sim.log -journal reports\P1\osd_sim.jou
if errorlevel 1 exit /b 1
echo INFO: bitstream
call "%VIVADO_ROOT%\bin\vivado.bat" -mode batch -source vivado_proj\scripts\build_bit_hdmi.tcl -log reports\P1\build_bit.log -journal reports\P1\build_bit.jou
if errorlevel 1 exit /b 1
echo INFO: build_hw PASS
exit /b 0
