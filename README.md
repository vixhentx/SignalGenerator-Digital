# SignalGenerator-Digital
SignalGenerator for Sine, Square and Triangle, using FPGA ans DAC | My FPGA Course Assignment

## 用户交互

无多级菜单，四路低有效按键经消抖后直接控制波形与频率；六位数码管实时显示设定频率（`000000~999999 Hz`，不显示波形类型），当前选中编辑位按设定半周期闪烁。

| 按键 | 信号 | 功能 |
| --- | --- | --- |
| `BTN0` | `buttons_n[0]` | 波形轮换：`00 正弦 -> 01 方波 -> 10 正三角 -> 11 反三角 -> 00` |
| `BTN1` | `buttons_n[1]` | 切换编辑数字位：`0 个位 -> 1 十位 -> ... -> 5 十万位 -> 0` |
| `BTN2` | `buttons_n[2]` | 当前选中位 `+1`（`9` 回绕至 `0`） |
| `BTN3` | `buttons_n[3]` | 当前选中位 `-1`（`0` 回绕至 `9`） |

### 模块数据流

```mermaid
flowchart LR
    BTN["BTN0~BTN3 (低有效)"] --> DB["button x4 (同步与消抖)"]
    DB --> CTRL["ui_ctrl (波形/频率/闪烁控制)"]
    CTRL --> WAVE["wave_sel (2 bit)"]
    CTRL --> FREQ["freq_hz (20 bit)"]
    CTRL --> DISP["freq_display (闪烁遮罩)"]
    DISP --> SEG["drivers/segment x6 (共阳极译码)"]
    SEG --> HEX["seg0~seg5 (实时频率)"]
```

### 交互状态与按键行为

```mermaid
flowchart TD
    RST["异步复位 rst_n=0"] --> INIT["默认: 正弦波(00), 1000 Hz, 选中个位(0), blink=0"]
    INIT --> IDLE["运行中: 实时显示 freq_hz, 选中位周期闪烁"]
    IDLE -->|"BTN0 按下"| W["wave_sel = wave_sel + 1 (00->01->10->11->00), 不影响显示与闪烁"]
    W --> IDLE
    IDLE -->|"BTN1 按下"| D["digit_sel = (digit_sel + 1) mod 6, blink 复位为 0 (常亮)"]
    D --> IDLE
    IDLE -->|"BTN2 按下"| ADD["当前位 +1 (9->0), 更新 freq_hz, blink 复位为 0 (常亮)"]
    ADD --> IDLE
    IDLE -->|"BTN3 按下"| SUB["当前位 -1 (0->9), 更新 freq_hz, blink 复位为 0 (常亮)"]
    SUB --> IDLE
    IDLE -->|"闪烁计数满 BLINK_HALF_PERIOD_MS"| BLK["blink 取反 (1 时熄灭选中位, 0 时点亮)"]
    BLK --> IDLE
```

