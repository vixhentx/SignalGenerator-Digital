// 频率可变的任意波形发生器 (DDS 核心: 相位累加器 + 1/4 周期对称压缩 ROM + 波形映射).
// 存储与对称性压缩:
//   - 取相位累加器高 7 位作为单周期相位索引 phase_idx (0~127, 共 128 点/周期, 步进 2.8125°).
//   - 正弦波利用 1/4 周期对称性 (half-sample offset: θ_k = (k + 0.5) * π / 64, k = 0..31),
//     仅需 32 × 7 位无符号幅度 ROM (共 224 bit), 无端点重复且四象限严格对称.
//   - 方波/正三角波/反三角波直接由 phase_idx 组合逻辑生成, 无需额外 ROM 与乘法器.
// 波形选择 (wave_sel):
//   - 2'b00: 正弦波 (Sine, 幅度 1~255, 中点 128)
//   - 2'b01: 方波 (Square, 0xFF / 0x00)
//   - 2'b10: 正三角波 (上升锯齿波, 0x00~0xFF)
//   - 2'b11: 反三角波 (下降锯齿波, 0xFF~0x00)
// 频率关系 (f_clk 为 clk 频率, N = PHASE_WIDTH):
//   - 输出波形频率: f_wave = (freq_word / 2^N) * f_clk
// 时钟与复位前提:
//   - clk 可直连板载 50 MHz (CLOCK_50) 或 PLL 输出时钟 (建议 <= 100 MHz).
//   - rst_n 为异步低有效复位, 释放前需保证 clk 稳定.
module wave_gen #(
    parameter int PHASE_WIDTH = 32  // 相位累加器位宽 N, 默认 32 位 (需 >= 7).
) (
    input  logic                   clk,          // 系统基准时钟 f_clk, 推荐 50 MHz.
    input  logic                   rst_n,        // 异步低有效复位, 释放前需保证 clk 稳定.
    input  logic [1:0]             wave_sel,     // 波形选择: 00正弦 01方波 10正三角 11反三角.
    input  logic [PHASE_WIDTH-1:0] freq_word,    // 频率控制字 ΔP, 决定相位累加步长; 为 0 时暂停更新.
    output logic [7:0]             sample_data,  // 当前波形采样值, 8 位无符号 (0x00~0xFF).
    output logic                   sample_valid  // 采样更新有效脉冲, 相位索引变化时拉高 1 拍.
);
    localparam logic [1:0] WAVE_SINE    = 2'b00;
    localparam logic [1:0] WAVE_SQUARE  = 2'b01;
    localparam logic [1:0] WAVE_TRI_POS = 2'b10;
    localparam logic [1:0] WAVE_TRI_NEG = 2'b11;

    logic [PHASE_WIDTH-1:0] phase_acc;
    logic [PHASE_WIDTH-1:0] phase_acc_next;
    logic [6:0]             phase_idx;
    logic [6:0]             phase_idx_next;
    logic [4:0]             q_addr;
    logic [6:0]             q_sine_mag;
    logic [7:0]             sine_data;
    logic [7:0]             wave_data;
    logic [7:0]             saw_pos;

    assign phase_acc_next = phase_acc + freq_word;
    assign phase_idx      = phase_acc[PHASE_WIDTH-1 -: 7];
    assign phase_idx_next = phase_acc_next[PHASE_WIDTH-1 -: 7];

    // 1/4 周期地址折叠: 象限 0/2 正序, 象限 1/3 逆序 (31 - offset)
    assign q_addr = phase_idx[5] ? (5'd31 - phase_idx[4:0]) : phase_idx[4:0];

    // 32 × 7 位正弦 1/4 周期查找表: round(127 * sin((k + 0.5) * pi / 64)), k = 0..31
    always_comb begin
        unique case (q_addr)
            5'd0:  q_sine_mag = 7'd3;
            5'd1:  q_sine_mag = 7'd9;
            5'd2:  q_sine_mag = 7'd16;
            5'd3:  q_sine_mag = 7'd22;
            5'd4:  q_sine_mag = 7'd28;
            5'd5:  q_sine_mag = 7'd34;
            5'd6:  q_sine_mag = 7'd40;
            5'd7:  q_sine_mag = 7'd46;
            5'd8:  q_sine_mag = 7'd51;
            5'd9:  q_sine_mag = 7'd57;
            5'd10: q_sine_mag = 7'd63;
            5'd11: q_sine_mag = 7'd68;
            5'd12: q_sine_mag = 7'd73;
            5'd13: q_sine_mag = 7'd78;
            5'd14: q_sine_mag = 7'd83;
            5'd15: q_sine_mag = 7'd88;
            5'd16: q_sine_mag = 7'd92;
            5'd17: q_sine_mag = 7'd96;
            5'd18: q_sine_mag = 7'd100;
            5'd19: q_sine_mag = 7'd104;
            5'd20: q_sine_mag = 7'd107;
            5'd21: q_sine_mag = 7'd111;
            5'd22: q_sine_mag = 7'd113;
            5'd23: q_sine_mag = 7'd116;
            5'd24: q_sine_mag = 7'd118;
            5'd25: q_sine_mag = 7'd121;
            5'd26: q_sine_mag = 7'd122;
            5'd27: q_sine_mag = 7'd124;
            5'd28: q_sine_mag = 7'd125;
            5'd29: q_sine_mag = 7'd126;
            5'd30: q_sine_mag = 7'd127;
            5'd31: q_sine_mag = 7'd127;
            default: q_sine_mag = 7'd0;
        endcase
    end

    // 上下半周期镜像展开: phase_idx[6]==0 在中点以上, ==1 在中点以下
    assign sine_data = phase_idx[6] ? (8'd128 - {1'b0, q_sine_mag})
                                    : (8'd128 + {1'b0, q_sine_mag});
    // 7 位相位索引扩展到 8 位满量程 (0..255)
    assign saw_pos   = {phase_idx, phase_idx[6]};

    always_comb begin
        unique case (wave_sel)
            WAVE_SINE:    wave_data = sine_data;
            WAVE_SQUARE:  wave_data = phase_idx[6] ? 8'h00 : 8'hFF;
            WAVE_TRI_POS: wave_data = saw_pos;
            WAVE_TRI_NEG: wave_data = ~saw_pos;
            default:      wave_data = 8'h80;
        endcase
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            phase_acc    <= '0;
            sample_data  <= 8'h80;
            sample_valid <= 1'b0;
        end else begin
            phase_acc <= phase_acc_next;
            if (phase_idx_next != phase_idx) begin
                sample_data  <= wave_data;
                sample_valid <= 1'b1;
            end else begin
                sample_valid <= 1'b0;
            end
        end
    end
endmodule
