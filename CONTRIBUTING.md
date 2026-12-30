# Contributing

Keep changes focused. Describe the affected desktop and platform version and how to reproduce a problem with synthetic data. Review [SECURITY.md](SECURITY.md) before submitting reports.

## Linux

Run the following from the repository root with CMake 3.20+ and a C++17 compiler. The helper tests run without a real VPN. Run them for both targets when changing shared behavior.

~~~bash
for target in fedora mint; do
  cmake -S "linux/$target" -B "build-$target" -DHELPER_ONLY=ON
  cmake --build "build-$target" -j2
  ctest --test-dir "build-$target" --output-on-failure
done
~~~

For a full desktop build use separate build directories with HELPER_ONLY=OFF and the Qt development packages in each installer. The Linux trees remain self-contained so either can be packaged independently. Keep corresponding fixes and tests in sync.

## Windows

See [the Windows build guide](windows/README.md). Build.ps1 runs the core and PowerShell tests. Exercise real service enrollment, UAC cancellation, live WireSock changes and reconnect failure on a disposable test profile before release.

## Updates

Run python3 release/test-feed.py with OpenSSL installed. The test creates temporary keys and simulates HTTPS downloads. Test a real HTTPS channel separately before enabling it for users.
