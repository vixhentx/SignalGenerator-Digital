// 用户交互控制器.
// 无多级菜单, 直接响应四个按键的消抖脉冲:
//   - BTN0 (wave_next_pressed): 波形轮换 00正弦 -> 01方波 -> 10正三角 -> 11反三角 -> 00.
//   - BTN1 (digit_next_pressed): 切换当前编辑的频率数字位 0(个位) -> ... -> 5(十万位) -> 0.
//   - BTN2 (add_pressed): 当前选中位 +1 (9 回绕至 0).
//   - BTN3 (sub_pressed): 当前选中位 -1 (0 回绕至 9).
// 内置闪烁节拍发生器: 切换位或增减数字时将 blink 复位为 0 (常亮).
module ui_ctrl #(
    parameter int CLK_FREQ_HZ          = 50_000_000,  // 系统时钟频率 (Hz).
    parameter int BLINK_HALF_PERIOD_MS = 500,         // 闪烁半周期 (ms).
    parameter int DEFAULT_FREQ_HZ      = 1_000        // 复位默认频率 (Hz, 0~999999).
) (
    input  logic        clk,                 // 系统时钟.
    input  logic        rst_n,               // 异步低有效复位.
    input  logic        wave_next_pressed,   // BTN0 按下脉冲: 波形轮换.
    input  logic        digit_next_pressed,  // BTN1 按下脉冲: 数字位切换.
    input  logic        add_pressed,         // BTN2 按下脉冲: 当前位 +1.
    input  logic        sub_pressed,         // BTN3 按下脉冲: 当前位 -1.
    output logic [1:0]  wave_sel,            // 波形选择: 00正弦 01方波 10正三角 11反三角.
    output logic [2:0]  digit_sel,           // 当前选中编辑位 (0~5).
    output logic        blink,               // 闪烁信号: 1 时熄灭选中位, 0 时正常显示.
    output logic [3:0]  digit0,              // 频率个位 (1 Hz).
    output logic [3:0]  digit1,              // 频率十位 (10 Hz).
    output logic [3:0]  digit2,              // 频率百位 (100 Hz).
    output logic [3:0]  digit3,              // 频率千位 (1 kHz).
    output logic [3:0]  digit4,              // 频率万位 (10 kHz).
    output logic [3:0]  digit5,              // 频率十万位 (100 kHz).
    output logic [19:0] freq_hz              // 当前设定频率 (Hz, 0~999999).
);
    localparam int RAW_BLINK_CYCLES = (CLK_FREQ_HZ / 1_000) * BLINK_HALF_PERIOD_MS;
    localparam int BLINK_CYCLES     = (RAW_BLINK_CYCLES < 1) ? 1 : RAW_BLINK_CYCLES;
    localparam int BLINK_CNT_WIDTH  = (BLINK_CYCLES <= 1) ? 1 : $clog2(BLINK_CYCLES);
    localparam logic [BLINK_CNT_WIDTH-1:0] BLINK_MAX = BLINK_CNT_WIDTH'(BLINK_CYCLES - 1);

    localparam logic [3:0] INIT_D0 = 4'(DEFAULT_FREQ_HZ % 10);
    localparam logic [3:0] INIT_D1 = 4'((DEFAULT_FREQ_HZ / 10) % 10);
    localparam logic [3:0] INIT_D2 = 4'((DEFAULT_FREQ_HZ / 100) % 10);
    localparam logic [3:0] INIT_D3 = 4'((DEFAULT_FREQ_HZ / 1_000) % 10);
    localparam logic [3:0] INIT_D4 = 4'((DEFAULT_FREQ_HZ / 10_000) % 10);
    localparam logic [3:0] INIT_D5 = 4'((DEFAULT_FREQ_HZ / 100_000) % 10);

    logic [BLINK_CNT_WIDTH-1:0] blink_cnt;
    logic [3:0]                 cur_digit;
    logic [3:0]                 next_digit;
    logic                       update_digit;

    always_comb begin
        unique case (digit_sel)
            3'd0:    cur_digit = digit0;
            3'd1:    cur_digit = digit1;
            3'd2:    cur_digit = digit2;
            3'd3:    cur_digit = digit3;
            3'd4:    cur_digit = digit4;
            3'd5:    cur_digit = digit5;
            default: cur_digit = digit0;
        endcase
    end

    always_comb begin
        update_digit = 1'b0;
        next_digit   = cur_digit;
        if (!digit_next_pressed) begin
            if (add_pressed && !sub_pressed) begin
                update_digit = 1'b1;
                next_digit   = (cur_digit >= 4'd9) ? 4'd0 : (cur_digit + 4'd1);
            end else if (sub_pressed && !add_pressed) begin
                update_digit = 1'b1;
                next_digit   = (cur_digit == 4'd0) ? 4'd9 : (cur_digit - 4'd1);
            end
        end
    end

    always_comb begin
        freq_hz = 20'd100_000 * {16'd0, digit5}
                + 20'd10_000  * {16'd0, digit4}
                + 20'd1_000   * {16'd0, digit3}
                + 20'd100     * {16'd0, digit2}
                + 20'd10      * {16'd0, digit1}
                + {16'd0, digit0};
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wave_sel  <= 2'b00;
            digit_sel <= 3'd0;
            blink     <= 1'b0;
            blink_cnt <= '0;
            digit0    <= INIT_D0;
            digit1    <= INIT_D1;
            digit2    <= INIT_D2;
            digit3    <= INIT_D3;
            digit4    <= INIT_D4;
            digit5    <= INIT_D5;
        end else begin
            // BTN0: 波形轮换, 独立于频率编辑与闪烁相位.
            if (wave_next_pressed) begin
                wave_sel <= wave_sel + 2'd1;
            end

            // BTN1 切换编辑位; BTN2/BTN3 调整当前位.
            if (digit_next_pressed) begin
                digit_sel <= (digit_sel == 3'd5) ? 3'd0 : (digit_sel + 3'd1);
                blink     <= 1'b0;
                blink_cnt <= '0;
            end else if (update_digit) begin
                unique case (digit_sel)
                    3'd0:    digit0 <= next_digit;
                    3'd1:    digit1 <= next_digit;
                    3'd2:    digit2 <= next_digit;
                    3'd3:    digit3 <= next_digit;
                    3'd4:    digit4 <= next_digit;
                    3'd5:    digit5 <= next_digit;
                    default: digit0 <= next_digit;
                endcase
                blink     <= 1'b0;
                blink_cnt <= '0;
            end else if (blink_cnt >= BLINK_MAX) begin
                blink_cnt <= '0;
                blink     <= ~blink;
            end else begin
                blink_cnt <= blink_cnt + BLINK_CNT_WIDTH'(1);
            end
        end
    end
endmodule
