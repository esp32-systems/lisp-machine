idf_component_register(SRCS main.c console.c devices.c REQUIRES components
                       EMBED_FILES ${CMAKE_CURRENT_LIST_DIR}/../../build/lispm.world)
