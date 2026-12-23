// 用户交互顶层模块: 连接四路按键消抖、交互控制器与六位数码管频率显示.
// 按键定义 (buttons_n, 低有效):
//   - buttons_n[0] (BTN0): 波形轮换 (00正弦 -> 01方波 -> 10正三角 -> 11反三角 -> 00)
//   - buttons_n[1] (BTN1): 频率编辑数字位切换 (0=个位 .. 5=十万位 -> 0)
//   - buttons_n[2] (BTN2): 当前选中数字位 +1 (9 -> 0 回绕)
//   - buttons_n[3] (BTN3): 当前选中数字位 -1 (0 -> 9 回绕)
// 显示策略: 实时显示频率 (000000~999999 Hz), 不显示波形类型, 当前选中编辑位按设定周期闪烁.
module ui_top #(
    parameter int CLK_FREQ_HZ          = 50_000_000,  // 系统时钟频率 (Hz).
    parameter int DEBOUNCE_MS          = 20,          // 按键消抖时间 (ms).
    parameter int BLINK_HALF_PERIOD_MS = 500,         // 当前位闪烁半周期 (ms).
    parameter int DEFAULT_FREQ_HZ      = 1_000        // 复位默认频率 (Hz, 0~999999).
) (
    input  logic        clk,        // 系统时钟.
    input  logic        rst_n,      // 异步低有效复位.
    input  logic [3:0]  buttons_n,  // BTN0~BTN3, 低电平有效.
    output logic [1:0]  wave_sel,   // 当前波形选择: 00正弦 01方波 10正三角 11反三角.
    output logic [19:0] freq_hz,    // 当前设定频率 (Hz, 0~999999).
    output logic [6:0]  seg0,       // 个位 (1 Hz) 数码管段选, 共阳极低有效.
    output logic [6:0]  seg1,       // 十位 (10 Hz) 数码管段选.
    output logic [6:0]  seg2,       // 百位 (100 Hz) 数码管段选.
    output logic [6:0]  seg3,       // 千位 (1 kHz) 数码管段选.
    output logic [6:0]  seg4,       // 万位 (10 kHz) 数码管段选.
    output logic [6:0]  seg5        // 十万位 (100 kHz) 数码管段选.
);
    logic       wave_next_pressed;
    logic       digit_next_pressed;
    logic       add_pressed;
    logic       sub_pressed;
    logic [2:0] digit_sel;
    logic       blink;
    logic [3:0] digit0;
    logic [3:0] digit1;
    logic [3:0] digit2;
    logic [3:0] digit3;
    logic [3:0] digit4;
    logic [3:0] digit5;

    button #(
        .CLK_FREQ_HZ (CLK_FREQ_HZ),
        .DEBOUNCE_MS (DEBOUNCE_MS)
    ) u_btn_wave (
        .clk        (clk),
        .rst_n      (rst_n),
        .n_pressing (buttons_n[0]),
        .pressed    (wave_next_pressed),
        .released   ()
    );

    button #(
        .CLK_FREQ_HZ (CLK_FREQ_HZ),
        .DEBOUNCE_MS (DEBOUNCE_MS)
    ) u_btn_digit (
        .clk        (clk),
        .rst_n      (rst_n),
        .n_pressing (buttons_n[1]),
        .pressed    (digit_next_pressed),
        .released   ()
    );

    button #(
        .CLK_FREQ_HZ (CLK_FREQ_HZ),
        .DEBOUNCE_MS (DEBOUNCE_MS)
    ) u_btn_add (
        .clk        (clk),
        .rst_n      (rst_n),
        .n_pressing (buttons_n[2]),
        .pressed    (add_pressed),
        .released   ()
    );

    button #(
        .CLK_FREQ_HZ (CLK_FREQ_HZ),
        .DEBOUNCE_MS (DEBOUNCE_MS)
    ) u_btn_sub (
        .clk        (clk),
        .rst_n      (rst_n),
        .n_pressing (buttons_n[3]),
        .pressed    (sub_pressed),
        .released   ()
    );

    ui_ctrl #(
        .CLK_FREQ_HZ          (CLK_FREQ_HZ),
        .BLINK_HALF_PERIOD_MS (BLINK_HALF_PERIOD_MS),
        .DEFAULT_FREQ_HZ      (DEFAULT_FREQ_HZ)
    ) u_ui_ctrl (
        .clk                (clk),
        .rst_n              (rst_n),
        .wave_next_pressed  (wave_next_pressed),
        .digit_next_pressed (digit_next_pressed),
        .add_pressed        (add_pressed),
        .sub_pressed        (sub_pressed),
        .wave_sel           (wave_sel),
        .digit_sel          (digit_sel),
        .blink              (blink),
        .digit0             (digit0),
        .digit1             (digit1),
        .digit2             (digit2),
        .digit3             (digit3),
        .digit4             (digit4),
        .digit5             (digit5),
        .freq_hz            (freq_hz)
    );

    freq_display u_freq_display (
        .digit_sel (digit_sel),
        .blink     (blink),
        .digit0    (digit0),
        .digit1    (digit1),
        .digit2    (digit2),
        .digit3    (digit3),
        .digit4    (digit4),
        .digit5    (digit5),
        .seg0      (seg0),
        .seg1      (seg1),
        .seg2      (seg2),
        .seg3      (seg3),
        .seg4      (seg4),
        .seg5      (seg5)
    );
endmodule
