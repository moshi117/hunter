# HUNTER 音效归属说明

本目录的六条 WAV 均为针对《HUNTER》补充包原创的程序合成音效。使用 Python、NumPy 和标准库 `wave` 生成，未使用录音、任何第三方音效样本或现有游戏音频。

| 文件 | 合成内容 |
| --- | --- |
| `vending_dispense.wav` | 硬币共振、机械卡扣、罐体撞击与衰减滚动 |
| `terminal_notify.wav` | 两个有泛音的短促来信提示音 |
| `terminal_send.wav` | 轻微升频气流与有泛音的确认瞬态 |
| `sam_ignite.wav` | 锁合低频、渐升的能量炉谐波与双侧喷流 |
| `tea_pour.wav` | 分层流水、随机水滴共振与陶瓷轻触 |
| `door_chime.wav` | 多次摆锤触发的铜铃不等距泛音与短反射 |

全部以 44,100 Hz、16-bit 线性 PCM 导出。终端来信与发送为单声道，其余为立体声。
