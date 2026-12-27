idf_component_register(SRCS main.c REQUIRES components)
if (NOT "$ENV{MODE}" STREQUAL "")
    target_compile_definitions(${COMPONENT_LIB} PRIVATE TEST_MODE="$ENV{MODE}")
endif()
