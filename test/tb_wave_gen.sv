`timescale 1ns/1ps

module tb_wave_gen;
    localparam int PHASE_WIDTH = 8; // 仿真采用 8 位相位累加器以缩短周期并便于观测

    localparam logic [1:0] WAVE_SINE    = 2'b00;
    localparam logic [1:0] WAVE_SQUARE  = 2'b01;
    localparam logic [1:0] WAVE_TRI_POS = 2'b10;
    localparam logic [1:0] WAVE_TRI_NEG = 2'b11;

    logic                   clk;
    logic                   rst_n;
    logic [1:0]             wave_sel;
    logic [PHASE_WIDTH-1:0] freq_word;
    logic [7:0]             sample_data;
    logic                   sample_valid;

    wave_gen #(
        .PHASE_WIDTH (PHASE_WIDTH)
    ) dut (
        .clk          (clk),
        .rst_n        (rst_n),
        .wave_sel     (wave_sel),
        .freq_word    (freq_word),
        .sample_data  (sample_data),
        .sample_valid (sample_valid)
    );

    initial clk = 1'b0;
    always #10 clk = ~clk; // 50 MHz (T = 20 ns)

    function automatic logic [7:0] expected_sample(input logic [1:0] sel, input int idx);
        case (sel)
            WAVE_SINE: begin
                case (idx)
                    0: return 8'd128;
                    1: return 8'd218;
                    2: return 8'd255;
                    3: return 8'd218;
                    4: return 8'd128;
                    5: return 8'd38;
                    6: return 8'd1;
                    7: return 8'd38;
                    default: return 8'h80;
                endcase
            end
            WAVE_SQUARE: begin
                return (idx < 4) ? 8'hFF : 8'h00;
            end
            WAVE_TRI_POS: begin
                case (idx)
                    0: return 8'd0;
                    1: return 8'd36;
                    2: return 8'd73;
                    3: return 8'd109;
                    4: return 8'd146;
                    5: return 8'd182;
                    6: return 8'd219;
                    7: return 8'd255;
                    default: return 8'h80;
                endcase
            end
            WAVE_TRI_NEG: begin
                case (idx)
                    0: return 8'd255;
                    1: return 8'd219;
                    2: return 8'd182;
                    3: return 8'd146;
                    4: return 8'd109;
                    5: return 8'd73;
                    6: return 8'd36;
                    7: return 8'd0;
                    default: return 8'h80;
                endcase
            end
            default: return 8'h80;
        endcase
    endfunction

    task automatic reset_dut(input logic [1:0] sel, input logic [PHASE_WIDTH-1:0] word);
        rst_n     = 1'b0;
        wave_sel  = sel;
        freq_word = word;
        #25;
        if (sample_data !== 8'h80 || sample_valid !== 1'b0) begin
            $display("FAIL: reset state sample_data=%0d sample_valid=%b expected 128/0 at t=%0t",
                     sample_data, sample_valid, $time);
            $fatal(1);
        end
        @(negedge clk);
        rst_n = 1'b1;
    endtask

    task automatic check_waveform(
        input string                  name,
        input logic [1:0]             sel,
        input logic [PHASE_WIDTH-1:0] word,
        input int                     cycles_per_sample
    );
        int valid_cnt;
        int clk_cnt;
        int prev_clk;
        logic [7:0] exp_val;

        reset_dut(sel, word);
        valid_cnt = 0;
        clk_cnt   = 0;
        prev_clk  = -1;

        // 连续检查两个完整周期 (16 个采样点)
        while (valid_cnt < 16) begin
            @(posedge clk);
            #1;
            clk_cnt = clk_cnt + 1;
            if (sample_valid) begin
                exp_val = expected_sample(sel, valid_cnt % 8);
                if (sample_data !== exp_val) begin
                    $display("FAIL [%s]: idx=%0d got=%0d exp=%0d at t=%0t",
                             name, valid_cnt % 8, sample_data, exp_val, $time);
                    $fatal(1);
                end
                if (cycles_per_sample > 0 && prev_clk >= 0) begin
                    if ((clk_cnt - prev_clk) != cycles_per_sample) begin
                        $display("FAIL [%s]: sample interval=%0d exp=%0d at t=%0t",
                                 name, clk_cnt - prev_clk, cycles_per_sample, $time);
                        $fatal(1);
                    end
                end
                prev_clk  = clk_cnt;
                valid_cnt = valid_cnt + 1;
            end
            if (clk_cnt > 1000) begin
                $display("FAIL [%s]: timeout waiting for samples at t=%0t", name, $time);
                $fatal(1);
            end
        end
        $display("PASS [%s]: verified 2 cycles (freq_word=%0d, interval=%0d clks)",
                 name, word, cycles_per_sample);
    endtask

    initial begin
        $dumpfile("tb_wave_gen.vcd");
        $dumpvars(0, tb_wave_gen);

        // 1. 验证 4 种波形在 freq_word = 64 (256/64 = 4 拍/点) 下的输出序列与间隔
        check_waveform("SINE_DIV4",    WAVE_SINE,    8'd64,  4);
        check_waveform("SQUARE_DIV4",  WAVE_SQUARE,  8'd64,  4);
        check_waveform("TRI_POS_DIV4", WAVE_TRI_POS, 8'd64,  4);
        check_waveform("TRI_NEG_DIV4", WAVE_TRI_NEG, 8'd64,  4);

        // 2. 验证改变频率控制字: freq_word = 128 (2 拍/点, 频率加倍)
        check_waveform("SINE_DIV2",    WAVE_SINE,    8'd128, 2);

        // 3. 验证 freq_word = 0 时暂停更新
        reset_dut(WAVE_SINE, 8'd0);
        repeat (20) begin
            @(posedge clk);
            #1;
            if (sample_valid !== 1'b0 || sample_data !== 8'h80) begin
                $display("FAIL [HOLD]: freq_word=0 got valid=%b data=%0d at t=%0t",
                         sample_valid, sample_data, $time);
                $fatal(1);
            end
        end
        $display("PASS [HOLD]: output paused when freq_word=0");

        $display("PASS: all wave_gen assertions passed.");
        $finish;
    end
endmodule
