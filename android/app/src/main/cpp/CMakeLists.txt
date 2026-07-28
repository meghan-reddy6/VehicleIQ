cmake_minimum_required(VERSION 3.10.2)

project(native_image_utils)

add_library(
    native_image_utils
    SHARED
    image_utils.cpp
)

target_link_libraries(
    native_image_utils
    log
)
