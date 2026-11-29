# 编钟音律

面向 iPhone 的原生离线节奏游戏，工程最低部署版本为 iOS 16.0，竖屏。演奏提供《楚风初起》《玉振回廊》《礼乐长鸣》三首原创短曲，各有雅、颂、大雅三档。钟体、谱面和编钟图鉴使用 SwiftUI 绘制。

## 打开工程

将本目录复制到装有 Xcode 的 Mac，打开 `ChimeRhythm.xcodeproj`，选择 ChimeRhythm scheme 和 iPhone 模拟器，运行。真机调试时，在 Signing & Capabilities 选择自己的签名团队。工程没有第三方依赖。源码和构建所需的曲谱、音频已经随工程提供。

macOS Monterey 12.5 或更新的 12.x 可使用 Xcode 14.2 和 iOS 16.2 模拟器。在工具栏运行目的地下拉框中选 **iPhone 14** 模拟器，再点击运行。如果列表里没有模拟器，可从 **Window → Devices and Simulators → Simulators** 添加设备。 [Apple Xcode 兼容性表](https://developer.apple.com/xcode/system-requirements/)

模拟器命令行构建：

```sh
xcodebuild -project ChimeRhythm.xcodeproj -scheme ChimeRhythm -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

只有在要重制谱面或音频时，才需运行 `python Tools/prepare.py`。工具将同一节拍表转换成九份谱面和三首伴奏，另生成高、中、低三种短音效。

## 课程验收路线

1. 首页打开曲目列表，依次切换三档难度，确认各档最高分和最佳评级独立显示。选曲演奏，前三至四拍为预备节拍。
2. 演奏中分别敲击高、中、低三层钟体。体验命中、良好与漏击，检查连击和进度。暂停后分别演示继续、重开、取消退出与确认退出。确认后应回到首页，本局不生成成绩，也不再出现在可恢复列表。
3. 完成一局，查看分数、最高连击、准确率、评级和文化卡片。演示再来一次、换一首和查看图鉴。重开 App 检查纪录，查看未解锁与已解锁的曲目。
4. 进行十题听钟辨音。顶部切换「简单（高/中/低音）」与「进阶（宫商角徵羽）」两种模式，敲钟试听（钟体有金色发光与涟漪动画），答对 +10、连对额外 +5、答错连击清零，十题后进入结算页查看总分、最高连对与古风评价，可再来一轮或返回首页。
5. 修改两个音量、震动、特效和偏移。切到后台再返回继续本局。重开 App 检查设置。最后演示清空成绩的取消与确认。
6. 用《礼乐长鸣》进行连续三分钟的真机性能测量，验证帧率、触点判定、冷启动、峰值内存和音画同步。课程报告的界面图和视频应取自真实运行。

## 参考资料与素材

- [湖北省博物馆《曾侯乙编钟》](https://www.hbww.org.cn/zgzb/p/4695.html) 提供出土、数量与悬挂层次资料。
- [湖北省博物馆《物华天宝 千古绝响》](https://www.hbww.org.cn/hhfz70n/p/9134.html) 提供“一钟双音”及鼓部铭文资料。
- 首页主图为参考曾侯乙编钟生成的展陈示意，其余钟体为程序绘制。将钮钟、甬钟、镈钟分别映射到高、中、低音是玩法约定。真实钟阵的中下层还有甬钟。
- [Wikimedia Commons 的 Stephan 铜钟录音](https://commons.wikimedia.org/wiki/File:Gong_or_bell_vibrant_(short).ogg) 标注 CC0，经筛选作为候选，下载连接失败。当前工程随包音效使用需求附录允许的自制合成钟声，三首伴奏为项目原创编排。
- 界面使用固定深色展陈配色。曲目卡可展开简介，也可直接开始演奏，以满足从首页两次点击开局的目标。
- 编钟图鉴新增历史导语与真实编钟照片（`Media/zenghouyi-photo.jpg`，CC BY-SA 4.0，作者 YouTable），并新增「五正声」科普板块。五正声音效 `Media/{gong,shang,jue,zhi,yu}.wav` 为与高/中/低钟声同款合成音色。
- 音乐鉴赏模块内置《楚商》《东方红》《九歌·东皇太一》三首曲目的赏析文案与播放控件，但随包音频需自行放入合法授权的录音，文件名依次为 `Media/piece_chushang`、`Media/piece_dongfanghong`、`Media/piece_jiuge`（支持 mp3/m4a/wav/aiff/caf）。未放入时页面会提示「音频未内置」并禁用播放。

## 验证状态

Windows 上可检查工程引用、谱面结构、谱面覆盖和 WAV 格式。Xcode 编译、界面截图、听感、设备兼容性和性能指标需在 Mac 或 iPhone 实测。谱面编辑器与双人对战属于需求文档中的后续规划。
