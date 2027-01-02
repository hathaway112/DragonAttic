<p align="center">
  <img src="house-icon/AppIcon.png" alt="白龙小屋图标" width="108">
</p>
<h1 align="center">白龙小屋 · DragonAttic</h1>
<p align="center">住在 Mac 刘海里的白龙娘。她会在窗沿上跑酷，扑过来抱住鼠标，也会替你接住拖来的文件。</p>
<p align="center">
  <a href="https://github.com/hathaway112/DragonAttic/releases/download/v1.4/DragonAttic-1.4-macOS-arm64.zip"><strong>下载白龙小屋 1.4</strong></a> ·
  <a href="https://github.com/hathaway112/DragonAttic/releases/download/v1.4/DragonAttic-Play.mp4"><strong>看踩空和抓鼠标（19 秒）</strong></a> ·
  <a href="https://github.com/hathaway112/DragonAttic/releases/download/v1.4/DragonAttic-Parkour.mp4">看跑酷（16 秒）</a> ·
  <a href="https://github.com/hathaway112/DragonAttic/releases/download/v1.4/DragonAttic-Features.mp4">逛小屋（15 秒）</a>
</p>
<p align="center">Apple 芯片 · macOS 14.2 或更高版本 · Swift / AppKit · 离线运行</p>
<p align="center">
  <img src="docs/room.png" width="468" alt="小屋展开后，戴耳机的白龙娘坐在海边阁楼，窗外是月亮和海港">
</p>

## 带她回家

1. 从 [v1.4 发布页](https://github.com/hathaway112/DragonAttic/releases/tag/v1.4) 下载安装包并解压，把「白龙小屋.app」放进「应用程序」再打开。更新前请先从小屋菜单退出旧版，再放回原来的安装位置。应用使用本地临时签名，尚未经过 Apple 公证。也可以按下方步骤从源码构建。
2. 把指针移到屏幕顶端，等她探头，再点一下进入房间。试试摸摸她的头，或点月亮、蘑菇灯和收音机。点图钉能固定房间，点向上箭头可收起。
3. 右键点刘海或菜单栏里的小屋图标，可以修改偏好或退出。想让她下次登录时出现，打开「登录时自动启动」。若显示「待允许」，点它可前往系统设置。新安装时此项默认关闭。

<p align="center">
  <img src="docs/island.png" width="744" alt="左边为刘海常态，右边为指针靠近后的音乐预览">
</p>

常态两边与摄像头区域对齐，悬停时向两侧对称展开，底部保留连续圆角。想给浏览器标签腾位置，可以开启「收起时只留细缝」。无刘海的显示器会在菜单栏下方显示圆角浮窗。

## 让她去跑酷

在同一块屏幕上把两三个窗口错开，给窗户上沿留约 100 点高度。点房间顶部的「去跑酷」，或按住 **⌥ Option** 点刘海或菜单栏小屋。她会顺着星绳爬下来，踩着窗沿助跑和跳跃。再点一下刘海就能提前叫她回来。

<p align="center">
  <a href="https://github.com/hathaway112/DragonAttic/releases/download/v1.4/DragonAttic-Parkour.mp4"><img src="docs/parkour.png" width="780" alt="模拟桌面上错开的三个窗口，白龙娘正沿着右侧窗口跑动"></a>
</p>

- 等她落稳，再拖动窗口标题栏。**慢慢拖**，她会跟着窗沿晃动。**突然抽走窗口**、关闭窗口或遮住落脚点，她会在空中多跑两步，低头看一眼，掉到下面的窗沿或桌面底部。右键可关闭「窗沿惯性与踩空」，恢复直接换路线。
- 她还在往目标窗沿跳的时候，移动目标会让她调整落点。切换桌面、改变显示器配置或进入睡眠时，她会直接回家。
- 跑酷时可以照常点击和输入。把文件拖到刘海，她会立刻回来接住。路线限于小屋所在的显示器。
- 右键打开「偶尔自动跑酷」后，约每四分钟尝试一次。房间展开、正在拖放、休息、低电量、低电量模式或开启「减弱动态效果」时不会自动出发。遇到覆盖整块显示器的窗口也会推迟。此选项默认关闭。

## 鼠标争夺战

1. 点房间顶部的「抓鼠标」，或按住 **⇧ Shift** 点刘海或菜单栏小屋，然后把鼠标移到桌面中央。等她扑过来，看见「抓到啦！」就可以带她兜圈了。
2. 快速左右来回晃一下，龙娘会沿着最后一甩的方向飞出去。慢慢移动会带着她一起晃。想让她松手，正常点一下鼠标、移到另一块屏幕或等几秒即可。**点击仍会落在指针下的应用上**，点刘海可以直接叫她回家。
3. 「偶尔主动抓鼠标」默认开启。启动约六分钟后，鼠标移动再停稳一会儿，她偶尔会主动出门。两次主动抓鼠标之间会休息约六到十分钟。跑酷时，把指针移到她身边也能邀请她玩。右键关掉这一项，仍可用按钮或快捷键手动玩。

主动出门沿用自动跑酷的休息、全屏和节能条件。按住鼠标、拖文件、打开小屋时不会自动开始。

## 暂存架和音乐盒

| 想做什么 | 操作 |
| --- | --- |
| 暂存文件或文件夹 | 拖到刘海或房间，或点加号选择。双击可在访达中定位，拖出时以复制方式提供文件。 |
| 移出和撤销 | 点叉号只会移除引用，点回转箭头可以撤销。暂存架保留文件位置，原件需要另行备份。 |
| 跟着本地歌曲律动 | 在音乐盒点「选歌播放」，或从暂存架选择歌曲。本地播放会跟随实际音量和节拍变化，支持 MP3、M4A、WAV 等系统可解码格式。 |
| 跟着其他播放器摇摆 | 自动模式检测 Apple Music、网易云音乐、酷狗音乐、QQ 音乐和 Spotify 等应用的活跃音频流。使用内置节拍，播放和暂停仍由原播放器控制。静音流也可能让她戴上耳机。 |
| 自己打拍子 | 连续点击「打拍子」设定五分钟的节奏，停止后回到自动模式。 |
| 收到小提醒 | 开启提醒后，未接电源且电量不高于 20% 时她会抱来电源线，23 点至次日 6 点会举起晚安牌。提醒只在小屋里出现。 |

## 隐私与性能

- 应用在本机运行，无需联网、辅助功能、麦克风或屏幕录制权限。跑酷只用窗口编号、位置、大小、层级和透明度等信息。应用不读取窗口标题和画面，不录制系统音频。
- 抓鼠标只采样系统提供的指针位置和按键状态。手势判断所用的短时轨迹仅保留在内存中，松手就清空。动画层允许点击穿透，不移动指针、不模拟点击。
- 暂存架在 `~/Library/Application Support/local.mafty.DragonAttic/Shelf.plist` 保存文件书签。应用偏好域为 `local.mafty.DragonAttic`。登录项由 macOS 管理，退出后本次登录期间不会被强制拉起。
- 动画按显示时间推进。刘海过渡和跑酷在支持的显示器上最高请求 120 帧，音乐与互动最高 60 帧。静止时降低刷新率，低电量模式下动态画面最高请求 30 帧。锁屏、切换用户和显示器休眠时暂停刷新。「减弱动态效果」会让刘海轮廓直接切换。

## 从源码构建

在 Apple 芯片 Mac 上准备好包含 Swift 和 macOS SDK 的命令行开发工具。在项目根目录运行下列命令，生成本地临时签名的 `build/白龙小屋.app`。

```sh
zsh build-house.sh
```

构建直接使用随附的 `house-icon/AppIcon.icns`。如要用自己的透明角色图片重绘图标，可先运行 `zsh house-icon/build.sh /path/to/character.png`。原始角色参考图留在本地。

### 验证

在有图形桌面的 Mac 上运行。前两条命令构建和启动独立的图形测试版，最后一条检查文件暂存、音乐信号、节拍、600 组跑酷路线、240 组变帧率鼠标互动和三个临时测试窗口。

```sh
zsh build-house.sh build/AtticTest.app test
build/AtticTest.app/Contents/MacOS/DragonAttic --integration
zsh tests/check.sh
```

测试版会自动退出。它使用独立的暂存模型和临时拖放粘贴板，把自身画面写入 `build/Validation`，检查刘海轮廓、鼠标穿透、文件拖放、召回、踩空和甩飞。鼠标轨迹、提醒与播放器交互使用模拟输入。窗口测试只移动自己创建的临时窗口。

### 演示和源码

运行 `zsh previews/play.sh` 可在 `build/previews` 生成窗沿和鼠标互动演示。运行 `zsh previews/build.sh` 可另外生成小屋、跑酷两段静音演示和一张刘海对照图。演示使用模拟桌面、窗口和指针，运动与绘制代码和应用共用。

- [刘海布局](house/Island.swift)、[显示时钟](house/MotionClock.swift)和[窗口交互](house/Panel.swift)共同控制展开和收起。
- [窗沿识别](house/WindowCourse.swift)、[路线计算](house/Parkour.swift)、[惯性、碰撞与手势](house/PlayPhysics.swift)、[动作绘制](house/RunnerArt.swift)与[出发和召回](house/Outing.swift)负责桌面互动。
- [音乐盒](Jukebox.swift)、[系统信号](Signals.swift)和[文件暂存](Shelf.swift)负责日常功能。
- 角色使用「呆傻龙娘」动作图集。阁楼背景与六格表情由 OpenAI 图像生成工具制作，详见[美术素材说明](assets/Illustrations.txt)。
