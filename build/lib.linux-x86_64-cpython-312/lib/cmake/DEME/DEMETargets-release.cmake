#----------------------------------------------------------------
# Generated CMake target import file for configuration "Release".
#----------------------------------------------------------------

# Commands may need to know the format version.
set(CMAKE_IMPORT_FILE_VERSION 1)

# Import target "DEME::simulator_multi_gpu" for configuration "Release"
set_property(TARGET DEME::simulator_multi_gpu APPEND PROPERTY IMPORTED_CONFIGURATIONS RELEASE)
set_target_properties(DEME::simulator_multi_gpu PROPERTIES
  IMPORTED_LINK_INTERFACE_LANGUAGES_RELEASE "CUDA;CXX"
  IMPORTED_LOCATION_RELEASE "${_IMPORT_PREFIX}/lib/libsimulator_multi_gpu.a"
  )

list(APPEND _cmake_import_check_targets DEME::simulator_multi_gpu )
list(APPEND _cmake_import_check_files_for_DEME::simulator_multi_gpu "${_IMPORT_PREFIX}/lib/libsimulator_multi_gpu.a" )

# Import target "DEME::DEMERuntimeDataHelper_python" for configuration "Release"
set_property(TARGET DEME::DEMERuntimeDataHelper_python APPEND PROPERTY IMPORTED_CONFIGURATIONS RELEASE)
set_target_properties(DEME::DEMERuntimeDataHelper_python PROPERTIES
  IMPORTED_LINK_INTERFACE_LANGUAGES_RELEASE "CXX"
  IMPORTED_LOCATION_RELEASE "${_IMPORT_PREFIX}/lib/libDEMERuntimeDataHelper_python.a"
  )

list(APPEND _cmake_import_check_targets DEME::DEMERuntimeDataHelper_python )
list(APPEND _cmake_import_check_files_for_DEME::DEMERuntimeDataHelper_python "${_IMPORT_PREFIX}/lib/libDEMERuntimeDataHelper_python.a" )

# Commands beyond this point should not need to know the version.
set(CMAKE_IMPORT_FILE_VERSION)
