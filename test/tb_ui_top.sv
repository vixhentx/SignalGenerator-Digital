`timescale 1ns/1ps

module tb_ui_top;
    localparam int CLK_FREQ_HZ          = 1_000;
    localparam int DEBOUNCE_MS          = 3;
    localparam int BLINK_HALF_PERIOD_MS = 10;
    localparam int DEFAULT_FREQ_HZ      = 1_000;
    localparam logic [6:0] SEG_BLANK    = 7'b111_1111;

    logic        clk;
    logic        rst_n;
    logic [3:0]  buttons_n;
    logic [1:0]  wave_sel;
    logic [19:0] freq_hz;
    logic [6:0]  seg0;
    logic [6:0]  seg1;
    logic [6:0]  seg2;
    logic [6:0]  seg3;
    logic [6:0]  seg4;
    logic [6:0]  seg5;

    ui_top #(
        .CLK_FREQ_HZ          (CLK_FREQ_HZ),
        .DEBOUNCE_MS          (DEBOUNCE_MS),
        .BLINK_HALF_PERIOD_MS (BLINK_HALF_PERIOD_MS),
        .DEFAULT_FREQ_HZ      (DEFAULT_FREQ_HZ)
    ) dut (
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

    initial clk = 1'b0;
    always #5 clk = ~clk;

    function automatic logic [6:0] seg_encode(input int d);
        case (d)
            0:       seg_encode = 7'b100_0000;
            1:       seg_encode = 7'b111_1001;
            2:       seg_encode = 7'b010_0100;
            3:       seg_encode = 7'b011_0000;
            4:       seg_encode = 7'b001_1001;
            5:       seg_encode = 7'b001_0010;
            6:       seg_encode = 7'b000_0010;
            7:       seg_encode = 7'b111_1000;
            8:       seg_encode = 7'b000_0000;
            9:       seg_encode = 7'b001_0000;
            default: seg_encode = SEG_BLANK;
        endcase
    endfunction

    task automatic wait_cycles(input int cycles);
        repeat (cycles) begin
            @(posedge clk);
        end
        #1;
    endtask

    task automatic press_button(input int idx);
        @(negedge clk);
        buttons_n[idx] = 1'b0;
        wait_cycles(6);
        @(negedge clk);
        buttons_n[idx] = 1'b1;
        wait_cycles(6);
    endtask

    task automatic glitch_button(input int idx);
        @(negedge clk);
        buttons_n[idx] = 1'b0;
        wait_cycles(2);
        @(negedge clk);
        buttons_n[idx] = 1'b1;
        wait_cycles(5);
    endtask

    // 校验 6 位段选输出; blank_idx == -1 表示全部常亮, 0~5 表示该位应熄灭.
    task automatic check_display(
        input string tag,
        input int    expected_freq,
        input int    blank_idx
    );
        logic [6:0] exp_seg [6];
        logic [6:0] got_seg [6];
        int         val;
        val = expected_freq;
        for (int i = 0; i < 6; i = i + 1) begin
            exp_seg[i] = (i == blank_idx) ? SEG_BLANK : seg_encode(val % 10);
            val = val / 10;
        end
        got_seg[0] = seg0;
        got_seg[1] = seg1;
        got_seg[2] = seg2;
        got_seg[3] = seg3;
        got_seg[4] = seg4;
        got_seg[5] = seg5;

        for (int i = 0; i < 6; i = i + 1) begin
            if (got_seg[i] !== exp_seg[i]) begin
                $display("FAIL [%s]: seg%0d got=%b exp=%b (freq=%0d, blank=%0d) at t=%0t",
                         tag, i, got_seg[i], exp_seg[i], expected_freq, blank_idx, $time);
                $fatal(1);
            end
        end
    endtask

    // 在给定超时周期内等待某个数码管进入熄灭或点亮状态.
    task automatic wait_seg_blank(
        input string tag,
        input int    idx,
        input logic  expect_blank
    );
        int   cnt;
        logic is_blank;
        cnt = 0;
        while (cnt < 30) begin
            case (idx)
                0:       is_blank = (seg0 === SEG_BLANK);
                1:       is_blank = (seg1 === SEG_BLANK);
                2:       is_blank = (seg2 === SEG_BLANK);
                3:       is_blank = (seg3 === SEG_BLANK);
                4:       is_blank = (seg4 === SEG_BLANK);
                default: is_blank = (seg5 === SEG_BLANK);
            endcase
            if (is_blank === expect_blank) begin
                return;
            end
            @(posedge clk);
            #1;
            cnt = cnt + 1;
        end
        $display("FAIL [%s]: timeout waiting seg%0d blank=%b at t=%0t",
                 tag, idx, expect_blank, $time);
        $fatal(1);
    endtask

    initial begin
        // 1. 复位初始状态检查: 默认正弦波 (00), 默认频率 1000 Hz, 数码管显示 001000.
        rst_n     = 1'b0;
        buttons_n = 4'b1111;
        wait_cycles(3);
        if (wave_sel !== 2'b00 || freq_hz !== 20'd1_000) begin
            $display("FAIL [reset]: wave_sel=%b freq_hz=%0d", wave_sel, freq_hz);
            $fatal(1);
        end
        check_display("reset display", 1_000, -1);
        @(negedge clk);
        rst_n = 1'b1;
        wait_cycles(2);
        $display("PASS [reset]: wave_sel=00 freq_hz=1000 display=001000");

        // 2. 消抖测试: 四路按钮短毛刺均不应改变状态.
        glitch_button(0);
        glitch_button(1);
        glitch_button(2);
        glitch_button(3);
        if (wave_sel !== 2'b00 || freq_hz !== 20'd1_000) begin
            $display("FAIL [bounce reject]: wave_sel=%b freq_hz=%0d", wave_sel, freq_hz);
            $fatal(1);
        end
        $display("PASS [bounce reject]: all 4 button glitches ignored");

        // 3. 闪烁测试: 初始选中第 0 位 (个位), 仅 seg0 熄灭又恢复, 其余 5 位常亮.
        wait_seg_blank("blink off seg0", 0, 1'b1);
        check_display("blink off display", 1_000, 0);
        wait_seg_blank("blink on seg0", 0, 1'b0);
        check_display("blink on display", 1_000, -1);
        $display("PASS [blink seg0]: only selected digit blinks");

        // 4. BTN0 波形轮换: 00 -> 01 -> 10 -> 11 -> 00; 显示始终为频率, 不显示波类型.
        for (int w = 1; w <= 4; w = w + 1) begin
            press_button(0);
            if (wave_sel !== 2'(w % 4)) begin
                $display("FAIL [wave cycle]: step=%0d got=%b exp=%b", w, wave_sel, 2'(w % 4));
                $fatal(1);
            end
            if (freq_hz !== 20'd1_000) begin
                $display("FAIL [wave cycle freq]: freq_hz=%0d", freq_hz);
                $fatal(1);
            end
        end
        $display("PASS [wave cycle]: 00->01->10->11->00 without altering frequency display");

        // 5. BTN1 切换至十位 (digit 1), 验证十位增减与 0/9 回绕以及闪烁跟随切换.
        press_button(1);
        wait_seg_blank("blink off seg1", 1, 1'b1);
        check_display("blink off seg1 display", 1_000, 1);

        // BTN2 (+1): 1000 -> 1010, 按下后立即点亮当前位.
        press_button(2);
        if (freq_hz !== 20'd1_010) begin
            $display("FAIL [add digit1]: got=%0d exp=1010", freq_hz);
            $fatal(1);
        end
        check_display("add digit1 display", 1_010, -1);

        // BTN3 (-1): 1010 -> 1000 -> 1090 (0 回绕到 9).
        press_button(3);
        if (freq_hz !== 20'd1_000) begin
            $display("FAIL [sub digit1 to 0]: got=%0d exp=1000", freq_hz);
            $fatal(1);
        end
        press_button(3);
        if (freq_hz !== 20'd1_090) begin
            $display("FAIL [sub digit1 wrap]: got=%0d exp=1090", freq_hz);
            $fatal(1);
        end
        check_display("sub digit1 wrap display", 1_090, -1);

        // BTN2 (+1): 1090 -> 1000 (9 回绕到 0).
        press_button(2);
        if (freq_hz !== 20'd1_000) begin
            $display("FAIL [add digit1 wrap]: got=%0d exp=1000", freq_hz);
            $fatal(1);
        end
        $display("PASS [digit1 +/- wrap]: 1000->1010->1000->1090->1000");

        // 6. 连续切换至千位 (3) 与十万位 (5), 再切换回绕至个位 (0).
        press_button(1); // -> digit 2 (百位)
        press_button(1); // -> digit 3 (千位)
        press_button(2); // 1000 -> 2000
        press_button(1); // -> digit 4 (万位)
        press_button(1); // -> digit 5 (十万位)
        press_button(2); // 2000 -> 102000
        if (freq_hz !== 20'd102_000) begin
            $display("FAIL [digit5 add]: got=%0d exp=102000", freq_hz);
            $fatal(1);
        end
        check_display("102000 display", 102_000, -1);
        wait_seg_blank("blink off seg5", 5, 1'b1);
        check_display("blink off seg5 display", 102_000, 5);

        press_button(1); // 5 -> 0 (回绕)
        press_button(2); // 102000 -> 102001
        if (freq_hz !== 20'd102_001) begin
            $display("FAIL [digit wrap to 0]: got=%0d exp=102001", freq_hz);
            $fatal(1);
        end
        check_display("102001 display", 102_001, -1);
        $display("PASS [digit wrap 5->0]: freq_hz=102001 and display matches");

        // 7. 切换波形期间, 数码管仍实时显示当前频率 102001, 不显示波形类型.
        press_button(0);
        if (wave_sel !== 2'b01 || freq_hz !== 20'd102_001) begin
            $display("FAIL [wave after edit]: wave_sel=%b freq_hz=%0d", wave_sel, freq_hz);
            $fatal(1);
        end
        $display("PASS [wave after edit]: wave_sel=01 while freq_hz stays 102001");

        // 8. 异步复位恢复默认值.
        @(negedge clk);
        rst_n = 1'b0;
        wait_cycles(2);
        if (wave_sel !== 2'b00 || freq_hz !== 20'd1_000) begin
            $display("FAIL [async reset]: wave_sel=%b freq_hz=%0d", wave_sel, freq_hz);
            $fatal(1);
        end
        check_display("async reset display", 1_000, -1);
        $display("PASS [async reset]: restored defaults");

        $display("PASS: all ui_top assertions passed.");
        $finish;
    end
endmodule
