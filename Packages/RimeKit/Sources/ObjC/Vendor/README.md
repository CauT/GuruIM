# glog ABI Headers

These headers are copied without modification from glog commit
`53d58e4531c7c90f71ddab503d915e027432447a`, matching the existing device and
simulator `libglog.xcframework`. `export.h` is the static-library generated
header. Copyright and license notices are retained in `glog/LICENSE.md` and
bundled with the app in `NativeDependencyNotices.txt`.

Source: https://github.com/google/glog

Do not use headers from a different glog release with this sink. In particular,
the newer `LogSink::send` uses `LogMessageTime`, not the old `struct tm` ABI.
The existing RIME/glog linker aliases remain necessary for librime 1.8.5.
