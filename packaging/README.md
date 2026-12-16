# 从源码构建 Perch Owl 安装包

在装有 Xcode 26、macOS 26 SDK 和 Python 3 的 Mac 上运行。构建脚本使用系统工具、Swift 编译器和固定版本的第三方依赖。

```sh
./test.sh
./packaging/build-dmg.sh 0.1.1
```

版本号只作示例。脚本会在 `dist/0.1.1/` 生成通用版 DMG 和同名 SHA-256 文件。已有同名输出时，脚本会停止。省略版本号时，脚本读取 Info.plist。

脚本为 Apple 芯片和 Intel 分别编译 Swift 程序。它还会生成应用图标、安装背景和内置示例。打包后，脚本会挂载映像，复制应用并检查签名、架构和示例进度。

## 依赖

- [runtime.sha256](runtime.sha256) 固定了 [CPython 3.13.18 的两个 macOS 归档和许可来源](https://github.com/astral-sh/python-build-standalone/releases/tag/20261211)。下载缓存位于 `.build/independent-downloads/`。每次打包都先校验散列。
- [requirements.txt](requirements.txt) 固定了 dmgbuild 和依赖包的版本与 SHA-256。
- 运行环境及其许可文本随应用保存在 `Contents/Resources/Runtime/`。应用采用本地签名。构建无需额外的 GitHub 账号或个人令牌。

## 发布

在 Actions 中手动运行 **Build and publish Perch Owl** 可测试打包。更新 main 上的打包脚本或工作流也会试构建。测试产物保留 7 天。这两种操作均不会发布版本。

要正式发布，在已测试的提交上推送新的 `v主版本.次版本.修订号` 标签。工作流根据标签确定版本，读取该提交的源码，构建并校验安装包。发布任务单独获取仓库写权限，核对标签提交和文件散列后上传。已有的 Release 保持原样。

旧版本 v0.1.0 的标签和附件保持不变。新流程适用于包含本次工作流更新的提交。
