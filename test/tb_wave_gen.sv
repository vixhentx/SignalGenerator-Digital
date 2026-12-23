`timescale 1ns/1ps

module tb_wave_gen;
    localparam int PHASE_WIDTH       = 10;  // 10 位累加器: 高 7 位为相位索引 (128 点/周期)
    localparam int SAMPLES_PER_CYCLE = 128;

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
        logic [7:0] first_cycle [SAMPLES_PER_CYCLE];

        reset_dut(sel, word);
        valid_cnt = 0;
        clk_cnt   = 0;
        prev_clk  = -1;

        // 连续运行两个完整周期 (256 个采样点): 检查采样间隔与周期性
        while (valid_cnt < SAMPLES_PER_CYCLE * 2) begin
            @(posedge clk);
            #1;
            clk_cnt = clk_cnt + 1;
            if (sample_valid) begin
                if (valid_cnt < SAMPLES_PER_CYCLE) begin
                    first_cycle[valid_cnt] = sample_data;
                end else if (sample_data !== first_cycle[valid_cnt % SAMPLES_PER_CYCLE]) begin
                    $display("FAIL [%s]: period mismatch idx=%0d got=%0d prev=%0d at t=%0t",
                             name, valid_cnt % SAMPLES_PER_CYCLE, sample_data,
                             first_cycle[valid_cnt % SAMPLES_PER_CYCLE], $time);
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
            if (clk_cnt > 4000) begin
                $display("FAIL [%s]: timeout waiting for samples at t=%0t", name, $time);
                $fatal(1);
            end
        end
        $display("PASS [%s]: 2 cycles periodic (freq_word=%0d, interval=%0d clks)",
                 name, word, cycles_per_sample);
    endtask

    initial begin
        $dumpfile("tb_wave_gen.vcd");
        $dumpvars(0, tb_wave_gen);

        // 1. 验证 4 种波形在 freq_word = 4 (2 拍/点) 下的采样间隔与周期性
        check_waveform("SINE_DIV2",    WAVE_SINE,    10'd4, 2);
        check_waveform("SQUARE_DIV2",  WAVE_SQUARE,  10'd4, 2);
        check_waveform("TRI_POS_DIV2", WAVE_TRI_POS, 10'd4, 2);
        check_waveform("TRI_NEG_DIV2", WAVE_TRI_NEG, 10'd4, 2);

        // 2. 验证频率加倍: freq_word = 8 (1 拍/点)
        check_waveform("SINE_DIV1",    WAVE_SINE,    10'd8, 1);

        // 3. 验证 freq_word = 0 时暂停更新
        reset_dut(WAVE_SINE, 10'd0);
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
