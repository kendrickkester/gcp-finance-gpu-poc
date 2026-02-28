cmake_minimum_required(VERSION 3.22)
project(black_scholes LANGUAGES CXX CUDA)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CUDA_STANDARD 17)

find_package(CUDAToolkit REQUIRED)

add_executable(black_scholes src/black_scholes.cu)
target_link_libraries(black_scholes PRIVATE CUDA::cudart)

target_compile_options(black_scholes PRIVATE
  $<$<COMPILE_LANGUAGE:CUDA>:-lineinfo>
)

option(BS_FAST_MATH "Enable --use_fast_math for CUDA compilation" OFF)
if (BS_FAST_MATH)
  target_compile_options(black_scholes PRIVATE
    $<$<COMPILE_LANGUAGE:CUDA>:--use_fast_math>
  )
endif()