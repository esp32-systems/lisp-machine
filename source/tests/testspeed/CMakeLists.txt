idf_component_register(SRCS main.c kernels.S REQUIRES components esp_driver_ppa esp_hw_support esp_mm)
if (NOT "$ENV{MODE}" STREQUAL "")
    target_compile_definitions(${COMPONENT_LIB} PRIVATE TEST_MODE="$ENV{MODE}")
endif()
