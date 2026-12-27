cmake_minimum_required(VERSION 3.10)
project(imgproc_qt C CXX)

set(CMAKE_C_STANDARD 99)
set(CMAKE_CXX_STANDARD 14)
set(BM ${CMAKE_SOURCE_DIR}/../vitis_project/imgproc_baremetal/src)

include_directories(
  ${CMAKE_SOURCE_DIR}/hal
  ${CMAKE_SOURCE_DIR}/hal/compat
  ${CMAKE_SOURCE_DIR}/common
  ${CMAKE_SOURCE_DIR}/daemon
  ${BM}
)

add_library(imgproc_fw STATIC
  ${BM}/pl_isp.c
  ${BM}/ov5640_sensor.c
  ${BM}/hdmi_vdma.c
  hal/hal.c
  hal/pl_iic_linux.c
  hal/adv7511_linux.c
  daemon/uart_cli_linux.c
  common/params.c
  daemon/cli.c
)
if(UNIX)
  target_link_libraries(imgproc_fw pthread)
endif()

add_executable(imgprocd daemon/imgprocd.c)
target_link_libraries(imgprocd imgproc_fw)

add_executable(imgproc-detect detect/detect.c)
target_link_libraries(imgproc-detect imgproc_fw)
if(UNIX)
  target_link_libraries(imgproc-detect m)
endif()

find_package(Qt5 COMPONENTS Widgets QUIET)
if(Qt5Widgets_FOUND)
  set(CMAKE_AUTOMOC ON)
  add_executable(imgproc-ui
    ui/main.cpp
    ui/MainWindow.cpp
    ui/OsdPresenter.cpp
    ui/theme.h
  )
  target_include_directories(imgproc-ui PRIVATE ${CMAKE_SOURCE_DIR}/ui)
  target_link_libraries(imgproc-ui Qt5::Widgets)
  add_custom_command(TARGET imgproc-ui POST_BUILD
    COMMAND ${CMAKE_COMMAND} -E copy_if_different
      ${CMAKE_SOURCE_DIR}/ui/theme.qss $<TARGET_FILE_DIR:imgproc-ui>/theme.qss)
else()
  message(WARNING "Qt5 Widgets not found; imgproc-ui skipped")
endif()

enable_testing()
add_executable(test_params tests/test_params.c)
target_link_libraries(test_params imgproc_fw)
add_test(NAME params COMMAND test_params)
