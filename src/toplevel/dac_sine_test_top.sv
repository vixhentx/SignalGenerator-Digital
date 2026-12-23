// DAC 测试用顶层模块: 固定频率、固定周期的正弦波发生器.
// 仅用于 DE10-Standard 板载 ADV7123 视频 DAC (VGA) 的模拟输出验证, 非本项目最终顶层模块.
// 内部复用 wave_gen (固定选择正弦波) 与 dac (R/G/B 三通道同时输出相同采样数据).
// 频率与周期关系 (默认 50 MHz 时钟下输出约 1 kHz 正弦波, 周期约 1 ms):
//   - FREQ_WORD = round(SINE_FREQ_HZ * 2^PHASE_WIDTH / CLK_FREQ_HZ)
//   - 实际输出频率: f_wave = (FREQ_WORD / 2^PHASE_WIDTH) * CLK_FREQ_HZ
// 时钟与复位前提:
//   - clk 直连板载 50 MHz (CLOCK_50) 或与 CLK_FREQ_HZ 一致的 PLL 时钟 (建议 <= 100 MHz).
//   - rst_n 为异步低有效复位, 释放前需保证 clk 稳定.
// 若板级工程需要保留 VGA_HS / VGA_VS 引脚, 可在外部引脚封装中将其置 0.
module dac_sine_test_top #(
    parameter int CLK_FREQ_HZ  = 50_000_000,  // 输入时钟频率 (Hz), 默认 50 MHz (CLOCK_50).
    parameter int SINE_FREQ_HZ = 1_000,       // 目标正弦波频率 (Hz), 默认 1 kHz (周期 1 ms).
    parameter int PHASE_WIDTH  = 32           // DDS 相位累加器位宽 (需 >= 7).
) (
    input  logic       clk,          // 系统时钟输入, 推荐 50 MHz (CLOCK_50).
    input  logic       rst_n,        // 异步低有效复位, 释放前需保证 clk 稳定.
    output wire        vga_clk,      // ADV7123 采样时钟, 与 clk 反相.
    output logic [7:0] vga_r,        // ADV7123 红色通道高 8 位数据.
    output logic [7:0] vga_g,        // ADV7123 绿色通道高 8 位数据.
    output logic [7:0] vga_b,        // ADV7123 蓝色通道高 8 位数据.
    output logic       vga_blank_n,  // 消隐控制, 低有效; 复位时拉低, 正常时恒高.
    output wire        vga_sync_n    // 复合同步控制, 低有效; 恒低以关闭 sync-on-green.
);
    localparam logic [1:0]             WAVE_SINE    = 2'b00;
    localparam logic [63:0]            CLK_FREQ_64  = {32'd0, CLK_FREQ_HZ};
    localparam logic [63:0]            SINE_FREQ_64 = {32'd0, SINE_FREQ_HZ};
    localparam logic [63:0]            FREQ_WORD_64 =
        ((SINE_FREQ_64 << PHASE_WIDTH) + (CLK_FREQ_64 >> 1)) / CLK_FREQ_64;
    localparam logic [PHASE_WIDTH-1:0] FREQ_WORD    = FREQ_WORD_64[PHASE_WIDTH-1:0];

    logic [7:0] sample_data;
    logic       sample_valid;

    wave_gen #(
        .PHASE_WIDTH (PHASE_WIDTH)
    ) u_wave_gen (
        .clk          (clk),
        .rst_n        (rst_n),
        .wave_sel     (WAVE_SINE),
        .freq_word    (FREQ_WORD),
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
