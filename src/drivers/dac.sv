// 本项目 DE10-Standard 板载 ADV7123 视频 DAC (VGA) 驱动.
// 单路 8 位无符号波形数据同时复制到 R/G/B 三通道, 便于示波器任选通道观测.
// clk 可直连板载 50 MHz (CLOCK_50) 或 PLL 输出时钟 (建议 <= 100 MHz).
// vga_clk 输出 ~clk, 使数据在 ADV7123 的 vga_clk 上升沿处于稳定中心窗口.
// rst_n 为异步低有效复位, 释放前需保证 clk 稳定.
// 本模块仅用于示波器模拟波形输出, 不产生 VGA_HS/VGA_VS 行场同步信号.
// 若接显示器或顶层保留了同步端口, 可在顶层将 VGA_HS/VGA_VS 置 0.
module dac (
    input  logic       clk,          // 模块输入/采样时钟, 推荐 50 MHz (CLOCK_50).
    input  logic       rst_n,        // 异步低有效复位, 释放前需保证 clk 稳定.
    input  logic [7:0] sample_data,  // 当前波形采样值, 8 位无符号 (0x00~0xFF).
    input  logic       sample_valid, // 采样有效标志, 高电平时锁存 sample_data.
    output wire        vga_clk,      // ADV7123 采样时钟, 与 clk 反相满足建立/保持时间.
    output logic [7:0] vga_r,        // ADV7123 红色通道高 8 位数据.
    output logic [7:0] vga_g,        // ADV7123 绿色通道高 8 位数据.
    output logic [7:0] vga_b,        // ADV7123 蓝色通道高 8 位数据.
    output logic       vga_blank_n,  // 消隐控制, 低有效; 复位时拉低(0V), 正常时恒高.
    output wire        vga_sync_n    // 复合同步控制, 低有效; 恒低以关闭 sync-on-green.
);
    logic [7:0] sample_reg;

    assign vga_clk    = ~clk;
    assign vga_sync_n = 1'b0;
    assign vga_r      = sample_reg;
    assign vga_g      = sample_reg;
    assign vga_b      = sample_reg;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sample_reg  <= 8'd0;
            vga_blank_n <= 1'b0;
        end else begin
            vga_blank_n <= 1'b1;
            if (sample_valid) begin
                sample_reg <= sample_data;
            end
        end
    end
endmodule
