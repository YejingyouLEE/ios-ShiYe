# 把拾页装到 iPhone 或 iPad

准备一台安装了 Xcode 的 Mac、一根支持数据传输的连接线，以及运行 iOS 16 或 iPadOS 16 及以上系统的设备。iPhone 和 iPad 共用同一份工程。

## 1. 下载并打开工程

在仓库首页选择 **Code → Download ZIP**，解压后双击 `ShiYe.xcodeproj`。请保留旁边的 `ShiYe` 文件夹，其中包含程序和图标。

只想在 Mac 上试用时，选择 Xcode 顶部的 iPhone 或 iPad 模拟器，按 **⌘R** 即可。下面的步骤用于真机。

## 2. 连接设备

用数据线把 iPhone 或 iPad 连到 Mac，解锁设备。如果提示「信任此电脑」，请先确认连接的是自己的电脑。等设备出现在 Xcode 顶部的运行目标列表里，选择自己的设备名称。

## 3. 在 Xcode 中设置签名

1. 打开 **Xcode → Settings → Apple Accounts**，登录自己的 Apple 账户。
2. 在左侧点蓝色的 **ShiYe** 工程，在 **TARGETS** 下选 **ShiYe**，打开 **Signing & Capabilities**。
3. 勾选 **Automatically manage signing**，在 **Team** 中选择自己的团队。使用免费个人账户时，团队旁一般会标注 **Personal Team**。如果看见 **Set Up Signing**，点进去选择团队。
4. 如果 **Bundle Identifier** 已被占用，将标识末尾换成一串独特的英文字母和数字。成功后保留这个标识，方便下次更新。

参见 [Apple 的真机签名说明](https://developer.apple.com/documentation/xcode/running-your-app-on-simulated-or-physical-devices)。

## 4. 在设备上运行

确认 Xcode 顶部选中的是自己的设备。点左上角的 ▶ 或按 **⌘R**。如果 Xcode 提示需要开发者模式，请先完成设备配对，再到设备的「设置 → 隐私与安全性 → 开发者模式」阅读系统提示。选择启用后，按提示重启、确认，再回到 Xcode 运行。参见 [Apple 的开发者模式说明](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device)。

当设备打开拾页首页，就可以拔线了。要给第二台设备安装，连接它并切换 Xcode 的运行目标，再运行一次。

> 免费个人团队的预置描述文件有效期为 7 天。到期后，用同一个账户和同一个应用标识重新运行工程。保留设备上原有的应用，卸载可能会丢失本机书架和进度。详见 [Apple 个人团队限制](https://developer.apple.com/cn/help/account/basics/about-your-developer-account)。

## 5. 加入第一本书

把 PDF 保存到「文件」App。打开拾页，点「打开 PDF」或「添加 PDF」，选中一本或多本书。点封面开始阅读。

[返回项目首页和操作说明](../README.md)
