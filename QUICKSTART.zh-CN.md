# TracePress 中文快速上手

这是一款用两条增益包络控制鼓组动态的压缩器。A 路默认恢复快，B 路恢复慢。你可以保留军鼓的冲击力，再决定后面几拍踩镲的起伏。

## 第一次试听

在 GitHub 选择 **Code → Download ZIP**，解压整个目录。打开 MATLAB 和 Audio Toolbox，把 MATLAB 的当前文件夹设为包含 `TracePress.m`、`TracePressMono.m` 和 `+tpkit` 的目录。如果还在使用参赛版，先关闭旧窗口，在 **MATLAB 命令窗口**里运行以下命令。

```matlab
clear classes
which TracePress -all
TracePress.demo()
```

确认最先列出的是新版文件。示例会自动拟合参考压缩器，应用参数，打开暂停的试听界面。完成计算后按 **Play**，打开循环，保持监听音量不变。

| 试听顺序 | 操作 | 听什么 |
| --- | --- | --- |
| 前 10 秒 | Dry → Output | 军鼓敲下后，踩镲多久恢复 |
| 中间 10 秒 | Single null → Fit null | 两种模型分别和参考相减，残差越小，当前片段越接近参考 |
| 最后 10 秒 | 返回 Output，来回调 B mix | A、B 两条包络各自保留了多少鼓声的尾部 |

两种残差都按相同系数衰减。听不到残差时保持音量，避免回到 Output 时突然过响。只有提供对齐的参考音频时才会显示 Fit null。有独立单路径模型可对照时才显示 Single null。

## 最容易混淆的参数

- **B mix / Memory** 调节两条增益包络的权重。0% 全用 A，100% 全用 B。两端都有压缩。想听原声请按 Dry。
- **Channels / Independent** 设为 Linked 时两声道共用增益，适合保持鼓组定位。Dual mono 让左右分别压缩，偏左的军鼓可能带来位置变化。真正的单声道轨请使用 TracePressMono。
- **Linked by / MeanLink** 在联动模式下选择检测较响的声道或两边幅度的平均值。Dual mono 下该设置不起作用。
- **Space 和 Anchor** 只出现在立体声版。Space 从 0 开始，正值拓宽合适的立体声细节，负值收窄。提高 Anchor 可以减少低频参与。固定声像或左右完全相同的素材上，正向拓宽可能很小。
- **Removed** 单独播放压缩和空间处理移除的部分，计算时忽略输出补偿。导出前切回 Output。

## 学习自己的压缩器

在 MATLAB 里运行 `TracePress.studio()`，可选两条路径。

1. **直接学习**　点 Load plugin，选择兼容的立体声效果器，调整它的参数，点 Learn plugin。默认会自动打开可编辑的试听窗口。取消 Open monitor after capture 就能先看误差曲线。
2. **从 Logic 导出的音频学习**　点 Save dry probe，导出测试信号。在 48 kHz 工程中只经目标压缩器处理，关闭归一化、淡入淡出和其他效果。测试信号不要送到监听音箱。用 Capture wet WAV 载入处理后的 WAV。再用 Music WAV 选择对齐的干声及参考音乐做听感对比。

Live 里的 **Save edits** 保存当前修改。Studio 里的 **Save preset** 保留原始拟合结果。用 Logic settings 查看对应的 AU 参数，手动填进 Logic。学习与滚动曲线在 MATLAB 运行，导出的 AU 和 VST3 主要提供实时处理参数。

## 单声道和验证

```matlab
audioTestBench(TracePressMono)
[p,r] = TracePress.example();
m = p.asMono();
audioTestBench(m)
```

`asMono()` 复制 12 个通用参数及采样率，同时清空包络历史。若只想试默认音色，运行第一行即可。

在装有兼容编译器的 Mac 上运行以下命令。第一行测试源代码、MATLAB 和 MEX，再分别构建并回读两个 VST3。后两行生成 Logic 使用的 AU。建议保留原版，先在空白工程验证新版。

```matlab
report = TracePress.verify(true)
generateAudioPlugin('-au','TracePress')
generateAudioPlugin('-au','TracePressMono')
```

查看 `report` 的立体声结果和 `report.Mono` 的单声道结果。测试结果的适用范围见 [README](README.md)。
