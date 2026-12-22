// 频率可变的任意波形发生器 (DDS 核心: 相位累加器 + 模 8 计数器 + 32x8 ROM 查找表).
// 依据试卷图 1-1 与图 1-3 实现:
//   - N 位相位累加器在每个 clk 上升沿累加 freq_word (ΔP), 产生溢出脉冲 phase_ovf.
//   - 溢出脉冲驱动模 8 计数器 sample_idx (ROM 基地址), 与 wave_sel (段地址) 拼接索引 ROM.
//   - ROM 共 4 段 × 8 点 = 32 × 8 位无符号采样值 (0x00~0xFF, 中点 0x80):
//       2'b00: 正弦波 (Sine)
//       2'b01: 方波 (Square)
//       2'b10: 正三角波 (上升锯齿波)
//       2'b11: 反三角波 (下降锯齿波)
// 频率关系 (f_clk 为 clk 频率, N = PHASE_WIDTH):
//   - 采样更新率: f_tick = (freq_word / 2^N) * f_clk
//   - 波形频率:   f_wave = f_tick / 8 = (freq_word / 2^(N+3)) * f_clk
// 时钟与复位前提:
//   - clk 可直连板载 50 MHz (CLOCK_50) 或 PLL 输出时钟 (建议 <= 100 MHz).
//   - rst_n 为异步低有效复位, 释放前需保证 clk 稳定.
// 输出可直接对接 src/drivers/dac.sv 的 sample_data 与 sample_valid 端口.
module wave_gen #(
    parameter int PHASE_WIDTH = 32  // 相位累加器位宽 N, 默认 32 位.
) (
    input  logic                   clk,          // 系统基准时钟 f_clk, 推荐 50 MHz.
    input  logic                   rst_n,        // 异步低有效复位, 释放前需保证 clk 稳定.
    input  logic [1:0]             wave_sel,     // 波形选择 (ROM 段地址): 00正弦 01方波 10正三角 11反三角.
    input  logic [PHASE_WIDTH-1:0] freq_word,    // 频率控制字 ΔP, 决定相位累加步长; 为 0 时暂停更新.
    output logic [7:0]             sample_data,  // 当前波形采样值, 8 位无符号 (0x00~0xFF).
    output logic                   sample_valid  // 采样更新有效脉冲, 每次相位溢出更新时拉高 1 拍.
);
    localparam logic [1:0] WAVE_SINE    = 2'b00;
    localparam logic [1:0] WAVE_SQUARE  = 2'b01;
    localparam logic [1:0] WAVE_TRI_POS = 2'b10;
    localparam logic [1:0] WAVE_TRI_NEG = 2'b11;

    logic [PHASE_WIDTH-1:0] phase_acc;
    logic [PHASE_WIDTH-1:0] phase_acc_next;
    logic                   phase_ovf;
    logic [2:0]             sample_idx;
    logic [4:0]             rom_addr;
    logic [7:0]             rom_data;

    assign {phase_ovf, phase_acc_next} = {1'b0, phase_acc} + {1'b0, freq_word};
    assign rom_addr                    = {wave_sel, sample_idx};

    // 32 x 8 位函数查找表 (段地址 wave_sel + 基地址 sample_idx)
    always_comb begin
        unique case (rom_addr)
            // 正弦波: round(128 + 127 * sin(2*pi*k/8)), k = 0..7
            {WAVE_SINE, 3'd0}: rom_data = 8'd128;
            {WAVE_SINE, 3'd1}: rom_data = 8'd218;
            {WAVE_SINE, 3'd2}: rom_data = 8'd255;
            {WAVE_SINE, 3'd3}: rom_data = 8'd218;
            {WAVE_SINE, 3'd4}: rom_data = 8'd128;
            {WAVE_SINE, 3'd5}: rom_data = 8'd38;
            {WAVE_SINE, 3'd6}: rom_data = 8'd1;
            {WAVE_SINE, 3'd7}: rom_data = 8'd38;

            // 方波: 前半周期高电平 (0xFF), 后半周期低电平 (0x00)
            {WAVE_SQUARE, 3'd0}: rom_data = 8'hFF;
            {WAVE_SQUARE, 3'd1}: rom_data = 8'hFF;
            {WAVE_SQUARE, 3'd2}: rom_data = 8'hFF;
            {WAVE_SQUARE, 3'd3}: rom_data = 8'hFF;
            {WAVE_SQUARE, 3'd4}: rom_data = 8'h00;
            {WAVE_SQUARE, 3'd5}: rom_data = 8'h00;
            {WAVE_SQUARE, 3'd6}: rom_data = 8'h00;
            {WAVE_SQUARE, 3'd7}: rom_data = 8'h00;

            // 正三角波 (上升锯齿): round(255 * k / 7), k = 0..7
            {WAVE_TRI_POS, 3'd0}: rom_data = 8'd0;
            {WAVE_TRI_POS, 3'd1}: rom_data = 8'd36;
            {WAVE_TRI_POS, 3'd2}: rom_data = 8'd73;
            {WAVE_TRI_POS, 3'd3}: rom_data = 8'd109;
            {WAVE_TRI_POS, 3'd4}: rom_data = 8'd146;
            {WAVE_TRI_POS, 3'd5}: rom_data = 8'd182;
            {WAVE_TRI_POS, 3'd6}: rom_data = 8'd219;
            {WAVE_TRI_POS, 3'd7}: rom_data = 8'd255;

            // 反三角波 (下降锯齿): round(255 * (7 - k) / 7), k = 0..7
            {WAVE_TRI_NEG, 3'd0}: rom_data = 8'd255;
            {WAVE_TRI_NEG, 3'd1}: rom_data = 8'd219;
            {WAVE_TRI_NEG, 3'd2}: rom_data = 8'd182;
            {WAVE_TRI_NEG, 3'd3}: rom_data = 8'd146;
            {WAVE_TRI_NEG, 3'd4}: rom_data = 8'd109;
            {WAVE_TRI_NEG, 3'd5}: rom_data = 8'd73;
            {WAVE_TRI_NEG, 3'd6}: rom_data = 8'd36;
            {WAVE_TRI_NEG, 3'd7}: rom_data = 8'd0;

            default: rom_data = 8'h80;
        endcase
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            phase_acc    <= '0;
            sample_idx   <= 3'd0;
            sample_data  <= 8'h80;
            sample_valid <= 1'b0;
        end else begin
            phase_acc <= phase_acc_next;
            if (phase_ovf) begin
                sample_data  <= rom_data;
                sample_idx   <= sample_idx + 3'd1;
                sample_valid <= 1'b1;
            end else begin
                sample_valid <= 1'b0;
            end
        end
    end
endmodule
