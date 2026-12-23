// 七段数码管 BCD 解码驱动.
// 共阳极编码: 段选低电平点亮 (out = {g, f, e, d, c, b, a}), 非 0~9 输入时全灭.
module segment (
    input  logic [3:0] in,  // BCD 数字输入 (0~9).
    output logic [6:0] out  // 共阳极七段数码管段选输出.
);
    always_comb begin
        unique case (in)
            4'd0:    out = 7'b100_0000;
            4'd1:    out = 7'b111_1001;
            4'd2:    out = 7'b010_0100;
            4'd3:    out = 7'b011_0000;
            4'd4:    out = 7'b001_1001;
            4'd5:    out = 7'b001_0010;
            4'd6:    out = 7'b000_0010;
            4'd7:    out = 7'b111_1000;
            4'd8:    out = 7'b000_0000;
            4'd9:    out = 7'b001_0000;
            default: out = 7'b111_1111;
        endcase
    end
endmodule
