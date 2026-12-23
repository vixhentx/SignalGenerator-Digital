// 按键消抖与边沿检测模块.
// 采用 2 级同步器 + 响应式消抖: 输入跳变时重置计数, 稳定达到阈值后产生单周期事件脉冲.
// 时钟与复位前提:
//   - clk 为系统时钟 (默认 50 MHz).
//   - rst_n 为异步低有效复位, 释放前需保证 clk 稳定.
module button #(
    parameter int CLK_FREQ_HZ = 50_000_000,  // 系统时钟频率 (Hz).
    parameter int DEBOUNCE_MS = 20           // 消抖时间 (ms).
) (
    input  logic clk,         // 系统时钟.
    input  logic rst_n,       // 异步低有效复位.
    input  logic n_pressing,  // 低电平有效的原始按键输入.
    output logic pressed,     // 按下事件脉冲 (高电平 1 拍).
    output logic released     // 松开事件脉冲 (高电平 1 拍).
);
    localparam int RAW_CYCLES      = (CLK_FREQ_HZ / 1_000) * DEBOUNCE_MS;
    localparam int DEBOUNCE_CYCLES = (RAW_CYCLES < 1) ? 1 : RAW_CYCLES;
    localparam int CNT_WIDTH       = (DEBOUNCE_CYCLES <= 1) ? 1 : $clog2(DEBOUNCE_CYCLES);
    localparam logic [CNT_WIDTH-1:0] DEBOUNCE_MAX = CNT_WIDTH'(DEBOUNCE_CYCLES - 1);

    logic                 sync_1;
    logic                 sync_2;
    logic                 stable_pressed;
    logic [CNT_WIDTH-1:0] debounce_cnt;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sync_1         <= 1'b1;
            sync_2         <= 1'b1;
            stable_pressed <= 1'b0;
            debounce_cnt   <= '0;
            pressed        <= 1'b0;
            released       <= 1'b0;
        end else begin
            sync_1   <= n_pressing;
            sync_2   <= sync_1;
            pressed  <= 1'b0;
            released <= 1'b0;

            if ((!sync_2) == stable_pressed) begin
                debounce_cnt <= '0;
            end else if (debounce_cnt >= DEBOUNCE_MAX) begin
                debounce_cnt   <= '0;
                stable_pressed <= !sync_2;
                if (!sync_2) begin
                    pressed <= 1'b1;
                end else begin
                    released <= 1'b1;
                end
            end else begin
                debounce_cnt <= debounce_cnt + CNT_WIDTH'(1);
            end
        end
    end
endmodule
