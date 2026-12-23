`timescale 1ns/1ps

module tb_button;
    localparam int CLK_FREQ_HZ = 1_000;
    localparam int DEBOUNCE_MS = 3;

    logic clk;
    logic rst_n;
    logic n_pressing;
    logic pressed;
    logic released;

    int press_pulses;
    int release_pulses;

    button #(
        .CLK_FREQ_HZ (CLK_FREQ_HZ),
        .DEBOUNCE_MS (DEBOUNCE_MS)
    ) dut (
        .clk        (clk),
        .rst_n      (rst_n),
        .n_pressing (n_pressing),
        .pressed    (pressed),
        .released   (released)
    );

    initial clk = 1'b0;
    always #5 clk = ~clk;

    always @(posedge clk) begin
        #1;
        if (rst_n) begin
            if (pressed) begin
                press_pulses = press_pulses + 1;
            end
            if (released) begin
                release_pulses = release_pulses + 1;
            end
        end
    end

    task automatic wait_cycles(input int cycles);
        repeat (cycles) begin
            @(posedge clk);
        end
        #2;
    endtask

    initial begin
        rst_n          = 1'b0;
        n_pressing     = 1'b1;
        press_pulses   = 0;
        release_pulses = 0;

        wait_cycles(3);
        if (pressed !== 1'b0 || released !== 1'b0) begin
            $display("FAIL [reset]: pressed=%b released=%b", pressed, released);
            $fatal(1);
        end
        @(negedge clk);
        rst_n = 1'b1;
        wait_cycles(4);

        // 1. 短于消抖时间的按下抖动毛刺不得产生任何事件.
        @(negedge clk);
        n_pressing = 1'b0;
        wait_cycles(2);
        @(negedge clk);
        n_pressing = 1'b1;
        wait_cycles(2);
        @(negedge clk);
        n_pressing = 1'b0;
        wait_cycles(1);
        @(negedge clk);
        n_pressing = 1'b1;
        wait_cycles(8);
        if (press_pulses != 0 || release_pulses != 0) begin
            $display("FAIL [press bounce]: press=%0d release=%0d", press_pulses, release_pulses);
            $fatal(1);
        end
        $display("PASS [press bounce]: glitches rejected");

        // 2. 稳定按下只产生一个 pressed 脉冲.
        @(negedge clk);
        n_pressing = 1'b0;
        wait_cycles(8);
        if (press_pulses != 1 || release_pulses != 0) begin
            $display("FAIL [debounced press]: press=%0d release=%0d", press_pulses, release_pulses);
            $fatal(1);
        end
        $display("PASS [debounced press]: single pressed pulse");

        // 3. 按住期间短于消抖时间的松开抖动不得产生 released 脉冲.
        @(negedge clk);
        n_pressing = 1'b1;
        wait_cycles(2);
        @(negedge clk);
        n_pressing = 1'b0;
        wait_cycles(8);
        if (press_pulses != 1 || release_pulses != 0) begin
            $display("FAIL [release bounce]: press=%0d release=%0d", press_pulses, release_pulses);
            $fatal(1);
        end
        $display("PASS [release bounce]: glitches rejected");

        // 4. 稳定松开只产生一个 released 脉冲, 空闲期间不重复触发.
        @(negedge clk);
        n_pressing = 1'b1;
        wait_cycles(8);
        if (press_pulses != 1 || release_pulses != 1) begin
            $display("FAIL [debounced release]: press=%0d release=%0d",
                     press_pulses, release_pulses);
            $fatal(1);
        end
        wait_cycles(8);
        if (press_pulses != 1 || release_pulses != 1) begin
            $display("FAIL [idle stability]: press=%0d release=%0d", press_pulses, release_pulses);
            $fatal(1);
        end
        $display("PASS [debounced release]: single released pulse and stable idle");

        $display("PASS: all button assertions passed.");
        $finish;
    end
endmodule
