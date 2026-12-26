# RimeKit

使用 Objective-C 调用 librime 的 api，并桥接到Swift中，最终由 Rime.swift 提供 librime 的相关 API。

依赖的 arm64 iOS 和模拟器静态库随仓库分发。在项目根目录执行 `make verify` 校验库与输入方案，无需下载旧版 Release。更新依赖时请阅读[构建输入说明](../../docs/harness/RIME_LOGGING_REPAIR.md)。

# 注意事项

`SbxlmRimeKitObjC` 与 `SbxlmRimeKit` 均为软链接，是为了解决声笔输入使用改版的 `librime`, 即 `"librime-sbxlm`
