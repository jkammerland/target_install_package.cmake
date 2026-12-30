# target_deploy_package()

Use CMake 4.5 or newer to stage a non-bundle executable and the shared libraries it links from the same build. Load the function through `find_package(target_install_package CONFIG REQUIRED)` or include `target_install_package.cmake` directly.

```cmake
add_library(engine SHARED engine.cpp)
add_executable(game main.cpp)
target_link_libraries(game PRIVATE engine)

target_deploy_package(game COMPONENT Deploy)
```

Call `target_deploy_package()` in the same directory as `add_executable()` so it can resolve directory-scoped imported targets. Build first and explicitly select the deployment component.

```sh
cmake -S . -B build -DCMAKE_BUILD_TYPE=Release
cmake --build build --config Release
cmake --install build --config Release --component Deploy --prefix "$PWD/stage"
```

The example installs the executable under `bin` and the shared library under the platform library directory, or beside the executable on DLL platforms. Supply relative `CMAKE_INSTALL_BINDIR` and `CMAKE_INSTALL_LIBDIR` values before registration to customize these paths.

## What gets installed

CMake's [RUNTIME_DEPENDENCY_TARGETS](https://cmake.org/cmake/help/v4.5/command/install.html#targets) follows links recursively. A static library can lead to a shared dependency, but the archive itself stays out of the deployment. Imported binaries from installed packages, dynamically loaded plugins, data files and system runtimes require separate provisioning. In particular, linking an SDK through an interface target does not bundle its imported shared libraries. Check the result on a host without the build tree or SDK on its search path.

Linux and macOS builds use relative loader paths for ordinary target links. The helper registers library name links so CMake can rewrite loader paths without changing build-tree lookup. A versioned library can include its unversioned symlink in the deployment. Custom install paths, disabled RPATH handling and complex link generator expressions require checking the resulting binaries. Use platform-specific packaging for application bundles and frameworks.

## SDK exports and CPack

Use a distinct component name for each deployment. Ordinary install rules and other deployments must not use that name. A full install skips deployment rules. To also provide an SDK export, register the executable separately with [target_install_package()](target_install_package.md).

When using [export_cpack()](export_cpack.md), explicitly select either one deployment or the ordinary components. Combining both can install the same executable twice. To create a standalone TGZ with relative archive paths, add the following call to the example above.

```cmake
export_cpack(
  GENERATORS TGZ
  COMPONENTS Deploy
  ADDITIONAL_CPACK_VARS CPACK_SET_DESTDIR OFF)
```

Run `cpack --config build/CPackConfig.cmake -C Release -B packages`. Use the staging override only with relative install destinations.
