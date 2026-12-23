// 信号发生器顶层模块: 集成用户交互 (ui_top)、DDS 波形发生器 (wave_gen) 与 ADV7123 DAC 驱动 (dac).
// 频率转换:
//   - 通过编译期定点数缩放系数将 freq_hz (0~999999 Hz) 转为 DDS 频率控制字 freq_word, 避免综合大位宽除法器.
//   - 目标关系: freq_word = round(freq_hz * 2^PHASE_WIDTH / CLK_FREQ_HZ), 要求 freq_hz < CLK_FREQ_HZ / 2.
//   - 约束: PHASE_WIDTH + SCALE_SHIFT <= 63, 默认 32 + 16 = 48.
// 时钟与复位前提:
//   - clk 可直连板载 50 MHz (CLOCK_50) 或与 CLK_FREQ_HZ 一致的 PLL 时钟 (建议 <= 100 MHz).
//   - rst_n 为异步低有效复位, 释放前需保证 clk 稳定.
// 若板级工程保留了 VGA_HS / VGA_VS 引脚, 可在外部引脚封装中将其置 0.
module signal_gen_top #(
    parameter int CLK_FREQ_HZ          = 50_000_000,  // 系统时钟频率 (Hz).
    parameter int DEBOUNCE_MS          = 20,          // 按键消抖时间 (ms).
    parameter int BLINK_HALF_PERIOD_MS = 500,         // 当前编辑位闪烁半周期 (ms).
    parameter int DEFAULT_FREQ_HZ      = 1_000,       // 复位默认频率 (Hz, 0~999999).
    parameter int PHASE_WIDTH          = 32           // DDS 相位累加器位宽 (需 >= 7).
) (
    input  logic       clk,          // 系统时钟输入, 推荐 50 MHz (CLOCK_50).
    input  logic       rst_n,        // 异步低有效复位, 释放前需保证 clk 稳定.
    input  logic [3:0] buttons_n,    // BTN0~BTN3, 低有效: 0波形轮换 1切换位 2+ 3-.
    output wire        vga_clk,      // ADV7123 采样时钟, 与 clk 反相.
    output logic [7:0] vga_r,        // ADV7123 红色通道高 8 位数据.
    output logic [7:0] vga_g,        // ADV7123 绿色通道高 8 位数据.
    output logic [7:0] vga_b,        // ADV7123 蓝色通道高 8 位数据.
    output logic       vga_blank_n,  // 消隐控制, 低有效; 复位时拉低, 正常时恒高.
    output wire        vga_sync_n,   // 复合同步控制, 低有效; 恒低以关闭 sync-on-green.
    output logic [6:0] seg0,         // 个位 (1 Hz) 数码管段选, 共阳极低有效.
    output logic [6:0] seg1,         // 十位 (10 Hz) 数码管段选.
    output logic [6:0] seg2,         // 百位 (100 Hz) 数码管段选.
    output logic [6:0] seg3,         // 千位 (1 kHz) 数码管段选.
    output logic [6:0] seg4,         // 万位 (10 kHz) 数码管段选.
    output logic [6:0] seg5          // 十万位 (100 kHz) 数码管段选.
);
    localparam int          SCALE_SHIFT     = 16;
    localparam logic [63:0] CLK_FREQ_64     = {32'd0, CLK_FREQ_HZ};
    localparam logic [63:0] DEFAULT_FREQ_64 = {32'd0, DEFAULT_FREQ_HZ};
    localparam logic [63:0] ROUND_OFFSET    = 64'd1 << (SCALE_SHIFT - 1);
    localparam logic [63:0] FREQ_SCALE_64   =
        ((64'd1 << (PHASE_WIDTH + SCALE_SHIFT)) + (CLK_FREQ_64 >> 1)) / CLK_FREQ_64;
    localparam logic [63:0] DEFAULT_WORD_64 =
        ((DEFAULT_FREQ_64 << PHASE_WIDTH) + (CLK_FREQ_64 >> 1)) / CLK_FREQ_64;
    localparam logic [PHASE_WIDTH-1:0] DEFAULT_FREQ_WORD = DEFAULT_WORD_64[PHASE_WIDTH-1:0];

    logic [1:0]             wave_sel;
    logic [19:0]            freq_hz;
    logic [PHASE_WIDTH-1:0] freq_word;
    logic [7:0]             sample_data;
    logic                   sample_valid;

    function automatic logic [PHASE_WIDTH-1:0] calc_freq_word(input logic [19:0] hz);
        calc_freq_word = PHASE_WIDTH'(
            (({44'd0, hz} * FREQ_SCALE_64) + ROUND_OFFSET) >> SCALE_SHIFT
        );
    endfunction

    // 寄存频率控制字, 隔离乘法路径与 DDS 相位累加器关键路径.
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            freq_word <= DEFAULT_FREQ_WORD;
        end else begin
            freq_word <= calc_freq_word(freq_hz);
        end
    end

    ui_top #(
        .CLK_FREQ_HZ          (CLK_FREQ_HZ),
        .DEBOUNCE_MS          (DEBOUNCE_MS),
        .BLINK_HALF_PERIOD_MS (BLINK_HALF_PERIOD_MS),
        .DEFAULT_FREQ_HZ      (DEFAULT_FREQ_HZ)
    ) u_ui_top (
        .clk       (clk),
        .rst_n     (rst_n),
        .buttons_n (buttons_n),
        .wave_sel  (wave_sel),
        .freq_hz   (freq_hz),
        .seg0      (seg0),
        .seg1      (seg1),
        .seg2      (seg2),
        .seg3      (seg3),
        .seg4      (seg4),
        .seg5      (seg5)
    );

    wave_gen #(
        .PHASE_WIDTH (PHASE_WIDTH)
    ) u_wave_gen (
        .clk          (clk),
        .rst_n        (rst_n),
        .wave_sel     (wave_sel),
        .freq_word    (freq_word),
        .sample_data  (sample_data),
        .sample_valid (sample_valid)
    );

    dac u_dac (
        .clk          (clk),
        .rst_n        (rst_n),
        .sample_data  (sample_data),
        .sample_valid (sample_valid),
        .vga_clk      (vga_clk),
        .vga_r        (vga_r),
        .vga_g        (vga_g),
        .vga_b        (vga_b),
        .vga_blank_n  (vga_blank_n),
        .vga_sync_n   (vga_sync_n)
    );
endmodule
