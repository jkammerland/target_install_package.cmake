# Multiple-Component Installs

CMake 4.4 accepts multiple names after `cmake --install --component`:

```bash
cmake --install build \
  --component Runtime Development \
  --prefix "$PWD/stage"
```

Repeating `--component` is equivalent. CMake 3.25 through 4.3 require one invocation per component.

Selected components do not pull in dependencies. Duplicate names run their install rules repeatedly, and unknown names are ignored. Omitting `--component` installs every non-`EXCLUDE_FROM_ALL` rule.

CMake 4.4.0 through 4.4.5 can return success after a component fails ([CMake issue 27906](https://gitlab.kitware.com/cmake/cmake/-/issues/27906)). CMake 4.5.0+ stops at the first failing component and returns a failure. On CMake 4.4, use separate serial invocations so each failure stops the sequence:

```bash
cmake --install build --component Runtime --prefix "$PWD/stage" &&
  cmake --install build --component Development --prefix "$PWD/stage"
```

This is a direct `cmake --install` feature. CPack component selection remains configured through `export_cpack()`.

## Installing independent subdirectories in parallel

On CMake 3.31+, the top-level producer can set `set_property(GLOBAL PROPERTY INSTALL_PARALLEL ON)` before adding subdirectories. After building, run `cmake --install build --parallel 2 --component Development --prefix "$PWD/stage"`.

CMake can run install scripts from different directories in any order. Keep destinations distinct and avoid reading files that another directory installs. Shared package exports finalize in the top-level directory, so independent subdirectory rules provide the opportunity for parallelism. On CMake versions before 4.5, use serial installation when you need reliable failure reporting.
