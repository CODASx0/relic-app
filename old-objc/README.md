# old - iOS 6 Compatible App

这是 `old` 项目的 Objective-C 版本，兼容 iOS 6.0+。

## 构建环境要求

| 项目 | 要求 |
|------|------|
| macOS | OS X 10.8 Mountain Lion 或 10.9 Mavericks |
| Xcode | 4.5 ~ 5.1.1 |
| iOS SDK | 6.x（Xcode 自带） |
| 目标架构 | armv7 / armv7s |
| 设备 | iPhone 3GS、4、4S、5 / iPad 2、3、4、Mini 1 / iPod Touch 4、5 |

## 构建步骤

### 1. 安装旧版 Xcode

从 https://developer.apple.com/download/all/ 下载 Xcode 5.1.1。
需要在兼容的旧版 macOS 上安装。

### 2. 在旧版 Xcode 中创建项目

1. 打开 Xcode → File → New → Project
2. 选择 "Empty Application"（iOS → Application）
3. Product Name: `old`
4. Organization Identifier: `codas`
5. **取消** "Use Core Data"
6. 确保语言选择 Objective-C
7. Deployment Target 设为 **6.0**

### 3. 替换源文件

用本目录中的文件替换生成的同名文件：
- `AppDelegate.h` / `AppDelegate.m`
- `ViewController.h` / `ViewController.m`
- `main.m`
- `Info.plist`

如果 Xcode 没有自动生成 ViewController，需要手动添加：
File → New → File → Objective-C Class → ViewController（Subclass of UIViewController）

### 4. 配置 Build Settings

- Architectures: `armv7 armv7s`
- iOS Deployment Target: `6.0`
- Code Signing: 使用你的开发者证书

### 5. 构建并运行

1. 用 USB 连接你的 iOS 6 设备
2. 在 Xcode 左上角选择你的设备
3. Command + R 运行

## 注意事项

- iOS 6 不支持 Swift、SwiftUI、SF Symbols、Auto Layout（有限支持）、tintColor 等
- 使用 `autoresizingMask` 替代 Auto Layout 做基本的布局适配
- emoji 在 iOS 6 上可能显示为旧版样式
