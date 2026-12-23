`timescale 1ns/1ps

module tb_signal_gen_top;
    localparam int         CLK_FREQ_HZ          = 10_000;
    localparam int         DEBOUNCE_MS          = 1;
    localparam int         BLINK_HALF_PERIOD_MS = 2;
    localparam int         DEFAULT_FREQ_HZ      = 100;
    localparam int         PHASE_WIDTH          = 16;
    localparam logic [6:0] SEG_BLANK            = 7'b111_1111;

    logic       clk;
    logic       rst_n;
    logic [3:0] buttons_n;
    wire        vga_clk;
    logic [7:0] vga_r;
    logic [7:0] vga_g;
    logic [7:0] vga_b;
    logic       vga_blank_n;
    wire        vga_sync_n;
    logic [6:0] seg0;
    logic [6:0] seg1;
    logic [6:0] seg2;
    logic [6:0] seg3;
    logic [6:0] seg4;
    logic [6:0] seg5;

    signal_gen_top #(
        .CLK_FREQ_HZ          (CLK_FREQ_HZ),
        .DEBOUNCE_MS          (DEBOUNCE_MS),
        .BLINK_HALF_PERIOD_MS (BLINK_HALF_PERIOD_MS),
        .DEFAULT_FREQ_HZ      (DEFAULT_FREQ_HZ),
        .PHASE_WIDTH          (PHASE_WIDTH)
    ) dut (
        .clk         (clk),
        .rst_n       (rst_n),
        .buttons_n   (buttons_n),
        .vga_clk     (vga_clk),
        .vga_r       (vga_r),
        .vga_g       (vga_g),
        .vga_b       (vga_b),
        .vga_blank_n (vga_blank_n),
        .vga_sync_n  (vga_sync_n),
        .seg0        (seg0),
        .seg1        (seg1),
        .seg2        (seg2),
        .seg3        (seg3),
        .seg4        (seg4),
        .seg5        (seg5)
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
        wait_cycles(14);
        @(negedge clk);
        buttons_n[idx] = 1'b1;
        wait_cycles(14);
    endtask

    task automatic check_display(input string tag, input int expected_freq, input int blank_idx);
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
                $display("FAIL [%s]: seg%0d got=%b exp=%b (freq=%0d) at t=%0t",
                         tag, i, got_seg[i], exp_seg[i], expected_freq, $time);
                $fatal(1);
            end
        end
    endtask

    task automatic check_dac_invariants();
        if (vga_r !== vga_g || vga_r !== vga_b) begin
            $display("FAIL [DAC RGB mismatch]: r=%0d g=%0d b=%0d at t=%0t",
                     vga_r, vga_g, vga_b, $time);
            $fatal(1);
        end
        if (vga_clk !== ~clk) begin
            $display("FAIL [DAC clk]: vga_clk=%b clk=%b at t=%0t", vga_clk, clk, $time);
            $fatal(1);
        end
        if (vga_sync_n !== 1'b0 || vga_blank_n !== 1'b1) begin
            $display("FAIL [DAC ctrl]: sync_n=%b blank_n=%b at t=%0t",
                     vga_sync_n, vga_blank_n, $time);
            $fatal(1);
        end
    endtask

    task automatic count_square_edges(input int cycles, output int edges);
        logic [7:0] prev;
        edges = 0;
        @(posedge clk);
        #1;
        prev = vga_r;
        repeat (cycles) begin
            @(posedge clk);
            #1;
            check_dac_invariants();
            if (vga_r !== 8'h00 && vga_r !== 8'hFF) begin
                $display("FAIL [square level]: got=%0h at t=%0t", vga_r, $time);
                $fatal(1);
            end
            if (vga_r !== prev) begin
                edges = edges + 1;
                prev  = vga_r;
            end
        end
    endtask

    initial begin
        int min_val;
        int max_val;
        int edges_100;
        int edges_200;
        int rise_steps;
        int fall_steps;
        logic [7:0] prev_sample;

        // 1. 复位检查.
        rst_n     = 1'b0;
        buttons_n = 4'b1111;
        wait_cycles(3);
        if (vga_blank_n !== 1'b0 || vga_sync_n !== 1'b0 ||
            vga_r !== 8'd0 || vga_g !== 8'd0 || vga_b !== 8'd0) begin
            $display("FAIL [reset DAC]: blank=%b sync=%b rgb=%0d/%0d/%0d",
                     vga_blank_n, vga_sync_n, vga_r, vga_g, vga_b);
            $fatal(1);
        end
        check_display("reset display", DEFAULT_FREQ_HZ, -1);
        @(negedge clk);
        rst_n = 1'b1;
        wait_cycles(3);
        $display("PASS [reset]: DAC blanked, display=000100");

        // 2. 默认正弦波输出检查 (100 Hz @ 10 kHz 时钟 -> 约 100 拍/周期).
        min_val = 255;
        max_val = 0;
        repeat (120) begin
            @(posedge clk);
            #1;
            check_dac_invariants();
            if (int'(vga_r) < min_val) min_val = int'(vga_r);
            if (int'(vga_r) > max_val) max_val = int'(vga_r);
        end
        if (min_val > 20 || max_val < 235) begin
            $display("FAIL [sine range]: min=%0d max=%0d", min_val, max_val);
            $fatal(1);
        end
        $display("PASS [sine]: range=%0d..%0d", min_val, max_val);

        // 3. BTN0 切换到方波 (01), 记录 400 拍内跳变次数 (约 4 个周期 -> 8 个边沿).
        press_button(0);
        wait_cycles(20);
        count_square_edges(400, edges_100);
        if (edges_100 < 7 || edges_100 > 9) begin
            $display("FAIL [square 100Hz]: edges=%0d exp~8", edges_100);
            $fatal(1);
        end
        $display("PASS [square 100Hz]: edges=%0d in 400 clks", edges_100);

        // 4. BTN1 切换至百位 (digit 2), BTN2 +1 (100 -> 200 Hz), 检查数码管与频率翻倍.
        press_button(1);
        press_button(1);
        press_button(2);
        check_display("200Hz display", 200, -1);
        wait_cycles(10);
        count_square_edges(400, edges_200);
        if (edges_200 < 15 || edges_200 > 17) begin
            $display("FAIL [square 200Hz]: edges=%0d exp~16", edges_200);
            $fatal(1);
        end
        $display("PASS [square 200Hz]: edges=%0d in 400 clks (freq doubled)", edges_200);

        // 5. BTN0 切换到正三角波 (上升锯齿) 与反三角波 (下降锯齿).
        press_button(0);
        wait_cycles(10);
        rise_steps  = 0;
        fall_steps  = 0;
        prev_sample = vga_r;
        repeat (120) begin
            @(posedge clk);
            #1;
            check_dac_invariants();
            if (vga_r > prev_sample) rise_steps = rise_steps + 1;
            if (vga_r < prev_sample) fall_steps = fall_steps + 1;
            prev_sample = vga_r;
        end
        if (rise_steps < 20 || fall_steps > 5) begin
            $display("FAIL [tri_pos]: rise=%0d fall=%0d", rise_steps, fall_steps);
            $fatal(1);
        end
        $display("PASS [tri_pos]: rise=%0d fall=%0d", rise_steps, fall_steps);

        press_button(0);
        wait_cycles(10);
        rise_steps  = 0;
        fall_steps  = 0;
        prev_sample = vga_r;
        repeat (120) begin
            @(posedge clk);
            #1;
            check_dac_invariants();
            if (vga_r > prev_sample) rise_steps = rise_steps + 1;
            if (vga_r < prev_sample) fall_steps = fall_steps + 1;
            prev_sample = vga_r;
        end
        if (fall_steps < 20 || rise_steps > 5) begin
            $display("FAIL [tri_neg]: rise=%0d fall=%0d", rise_steps, fall_steps);
            $fatal(1);
        end
        $display("PASS [tri_neg]: rise=%0d fall=%0d", rise_steps, fall_steps);

        $display("PASS: all signal_gen_top assertions passed.");
        $finish;
    end
endmodule
