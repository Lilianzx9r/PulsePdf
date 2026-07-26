cmake_minimum_required(VERSION 3.14...3.25)
project(runner LANGUAGES CXX)

# ── generated_plugin_registrant.cc ────────────────────────────────────────────
# Written by `flutter pub get` directly at:
#     windows/flutter/generated_plugin_registrant.cc
# FLUTTER_MANAGED_DIR is set in the ROOT windows/CMakeLists.txt, available
# here because that file calls add_subdirectory("flutter") before
# add_subdirectory("runner").

set(GENERATED_REGISTRANT "${FLUTTER_MANAGED_DIR}/generated_plugin_registrant.cc")

if(EXISTS "${GENERATED_REGISTRANT}")
  set(RUNNER_SOURCES
    "flutter_window.cpp"
    "main.cpp"
    "utils.cpp"
    "win32_window.cpp"
    "${GENERATED_REGISTRANT}"
  )
else()
  message(WARNING
    "\n"
    "  generated_plugin_registrant.cc not found at:\n"
    "    ${GENERATED_REGISTRANT}\n"
    "  Run: flutter clean && flutter pub get\n"
    "  A stub with NO registered plugins will be used for now.\n")
  set(STUB_FILE "${CMAKE_CURRENT_BINARY_DIR}/stub_registrant.cc")
  file(WRITE "${STUB_FILE}"
    "#include <flutter/plugin_registry.h>\n"
    "void RegisterPlugins(flutter::PluginRegistry* registry) {}\n"
  )
  set(RUNNER_SOURCES
    "flutter_window.cpp"
    "main.cpp"
    "utils.cpp"
    "win32_window.cpp"
    "${STUB_FILE}"
  )
endif()

add_executable(${BINARY_NAME} WIN32 ${RUNNER_SOURCES} "Runner.rc" "runner.exe.manifest")
apply_standard_settings(${BINARY_NAME})
target_compile_definitions(${BINARY_NAME} PRIVATE "NOMINMAX")
target_compile_definitions(${BINARY_NAME} PRIVATE "APPLICATION_ID=\"com.example.pulse_pdf\"")

# flutter_wrapper_app (NOT flutter_wrapper_core — that target does not exist
# in the correct upstream structure; see windows/flutter/CMakeLists.txt for
# the CORE/PLUGIN/APP source grouping rationale) provides
# flutter_engine.cc + flutter_view_controller.cc + core_implementations.cc +
# standard_codec.cc — everything the runner executable needs to host the
# Flutter engine and register plugins.
target_link_libraries(${BINARY_NAME} PRIVATE flutter flutter_wrapper_app)
target_link_libraries(${BINARY_NAME} PRIVATE "dwmapi.lib")

target_include_directories(${BINARY_NAME} PRIVATE
  "${CMAKE_SOURCE_DIR}"
  "${FLUTTER_MANAGED_DIR}"
)

add_dependencies(${BINARY_NAME} flutter_assemble)
