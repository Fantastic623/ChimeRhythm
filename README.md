# 编钟音律 · ChimeRhythm

《编钟音律》是一款以曾侯乙编钟为灵感的原生 iPhone 离线节奏游戏。玩家可以跟着原创伴奏敲击编钟，也可以在听音辨钟中尝试分辨高、中、低音区，再到图鉴了解钟体形制与曲目背景。

![三层编钟展陈示意](Media/home-hero.jpg)

*图为项目首页使用的编钟展陈示意。*

## 玩法

| 模式 | 玩法 |
| --- | --- |
| **节奏演奏** | 在音符到达判定线时敲击对应的高、中、低音钟键。结算会显示得分、最高连击、准确率和评级。 |
| **听音辨钟** | 点击钟身任意位置试听，也可用钟下方的按钮重听。每轮十题，从高、中、低三个音区中作答，答题后查看解析。 |
| **编钟图鉴** | 了解不同钟体的形制与「一钟双音」，完成演奏后解锁对应曲目的背景介绍。 |

收录《楚风初起》《玉振回廊》《礼乐长鸣》三首原创短曲，每首都有**雅、颂、大雅**三档难度。演奏支持暂停、继续和重开，成绩与设置保存在本机。可在设置中调整音乐、音效、触觉反馈和判定偏移。

放图片：

## 如何运行

项目使用 **SwiftUI** 构建界面、使用 **AVFoundation** 播放音频，最低部署目标是 **iOS 16.0**。工程随附曲谱和音频，无需安装第三方依赖。

1. 在仓库页点击 **Code → Download ZIP**，下载并解压。
2. 在 Mac 上用 Xcode 打开 `ChimeRhythm.xcodeproj`。
3. 在工具栏选择 `ChimeRhythm` 运行方案和一个 iPhone 模拟器。
4. 点击左上方的 ▶，或按 `⌘R`。

可使用 **macOS Monterey 12.5 或更新的 12.x、Xcode 14.2、iPhone 14 Pro（iOS 16.2）模拟器**。其他 Xcode 与 macOS 的搭配见 [Apple 的 Xcode 系统要求](https://developer.apple.com/cn/xcode/system-requirements/)。

如需在 Mac 终端检查模拟器构建，可在项目根目录运行：

```sh
xcodebuild -project ChimeRhythm.xcodeproj \
  -scheme ChimeRhythm \
  -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO build
```

## 代码与资源

| 路径 | 内容 |
| --- | --- |
| [`App/Interface.swift`](App/Interface.swift) | 首页、导航、图鉴、设置与共用界面组件 |
| [`App/Play.swift`](App/Play.swift) | 选曲、演奏画面、暂停、结算与听音辨钟 |
| [`App/Core.swift`](App/Core.swift) | 曲目与谱面数据、音符判定、评分和成绩模型 |
| [`App/Audio.swift`](App/Audio.swift) | 伴奏播放、钟声音效和演奏计时 |
| [`Media/`](Media/) | 首页主图、三首伴奏、三种钟声音效和九份 JSON 谱面 |
| [`Tools/prepare.py`](Tools/prepare.py) | 生成音频、谱面和 Xcode 工程文件 |

日常运行直接使用仓库里的资源。需要重制时，可从根目录运行 `python3 Tools/prepare.py`，并在提交前检查生成文件的差异。

## 验证与协作

改动后可以用下面三条路线验证：

- **演奏**：选择一首曲目，试听伴奏并按下三个音区的钟键。暂停后先试取消退出，再确认退出，检查能否回到首页。另完成一局，检查结算和最高分。
- **听音辨钟**：分别点击钟体中央、两侧和下沿试听，再用钟下方的按钮重听。完成作答，检查答案解析、正确率和重新开始。
- **图鉴与设置**：完成一局后检查曲目是否解锁。调整音量或判定偏移，重启应用后检查设置是否保留。

欢迎通过 **Issues** 记录问题或提出建议。修复或新增功能时，请从 `main` 创建分支，通过 **Pull Request** 提交。请在 PR 中说明改动、验证步骤以及使用的 Xcode 和模拟器版本。界面改动可以附上运行截图。

## 文化参考与素材

- 图鉴中的文物背景参考 [湖北省博物馆《曾侯乙编钟》](https://www.hbww.org.cn/zgzb/p/4695.html) 和 [《物华天宝 千古绝响》](https://www.hbww.org.cn/hhfz70n/p/9134.html)。
- 首页主图是以曾侯乙编钟为参考生成的展陈示意。游戏把钟声简化为三个代表音区，便于进行节奏演奏和辨音练习。
- 三首伴奏为项目原创编排，钟声音效由项目脚本合成。
