# Comparing native and explicit dependency discovery

Use CMake 4.5.x and a C++ compiler. This isolated experiment pins the activation value from the [CMake 4.5 experimental features guide](https://github.com/Kitware/CMake/blob/v4.5.0/Help/dev/experimental.rst#export-package-dependencies). It creates two static libraries with the same private dependency. The package name `TipProvider` differs from the imported target `Vendor::implementation`.

Run from this directory with a fresh build tree.

```sh
cmake -S . -B build
cmake --build build --config Release
cmake --install build --config Release --prefix "$PWD/build/original"
cmake -E rename build/original build/moved
for mode in Native Explicit; do
  cmake -S consumer -B "build/use-$mode" -Dmode="$mode" \
    -DCMAKE_PREFIX_PATH="$PWD/build/moved" -DTipProvider_DIR="$PWD/provider" &&
  cmake --build "build/use-$mode" --config Release || exit 1
done
```

Compare the two config files in `build/moved/share/cmake`. Native export derives the provider from the link interface. The explicit config preserves `CONFIG` in the dependency lookup. Each consumer starts with a separate cache so discovery by one package cannot mask a missing lookup in the other.

Use `PUBLIC_DEPENDENCIES` or `COMPONENT_DEPENDENCIES` in production. This comparison keeps native discovery separate from the wrapper to avoid duplicate calls and unconditional discovery of optional dependencies.
