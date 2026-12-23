// 六位数码管实时频率显示模块.
// 仅实时显示频率 (000000~999999 Hz), 不显示波形类型.
// 共阳极段选低电平点亮; blink 为高时熄灭当前选中编辑位 digit_sel 以实现闪烁提示.
module freq_display (
    input  logic [2:0] digit_sel,  // 当前选中编辑位 (0=个位 .. 5=十万位).
    input  logic       blink,      // 闪烁控制: 1 时熄灭选中位, 0 时全部正常显示.
    input  logic [3:0] digit0,     // 频率个位 (1 Hz).
    input  logic [3:0] digit1,     // 频率十位 (10 Hz).
    input  logic [3:0] digit2,     // 频率百位 (100 Hz).
    input  logic [3:0] digit3,     // 频率千位 (1 kHz).
    input  logic [3:0] digit4,     // 频率万位 (10 kHz).
    input  logic [3:0] digit5,     // 频率十万位 (100 kHz).
    output logic [6:0] seg0,       // 个位数码管段选 (共阳极低有效).
    output logic [6:0] seg1,       // 十位数码管段选.
    output logic [6:0] seg2,       // 百位数码管段选.
    output logic [6:0] seg3,       // 千位数码管段选.
    output logic [6:0] seg4,       // 万位数码管段选.
    output logic [6:0] seg5        // 十万位数码管段选.
);
    localparam logic [6:0] SEG_BLANK = 7'b111_1111;

    logic [6:0] decoded_seg0;
    logic [6:0] decoded_seg1;
    logic [6:0] decoded_seg2;
    logic [6:0] decoded_seg3;
    logic [6:0] decoded_seg4;
    logic [6:0] decoded_seg5;

    segment u_seg0 (.in(digit0), .out(decoded_seg0));
    segment u_seg1 (.in(digit1), .out(decoded_seg1));
    segment u_seg2 (.in(digit2), .out(decoded_seg2));
    segment u_seg3 (.in(digit3), .out(decoded_seg3));
    segment u_seg4 (.in(digit4), .out(decoded_seg4));
    segment u_seg5 (.in(digit5), .out(decoded_seg5));

    assign seg0 = (blink && (digit_sel == 3'd0)) ? SEG_BLANK : decoded_seg0;
    assign seg1 = (blink && (digit_sel == 3'd1)) ? SEG_BLANK : decoded_seg1;
    assign seg2 = (blink && (digit_sel == 3'd2)) ? SEG_BLANK : decoded_seg2;
    assign seg3 = (blink && (digit_sel == 3'd3)) ? SEG_BLANK : decoded_seg3;
    assign seg4 = (blink && (digit_sel == 3'd4)) ? SEG_BLANK : decoded_seg4;
    assign seg5 = (blink && (digit_sel == 3'd5)) ? SEG_BLANK : decoded_seg5;
endmodule
