// 本项目 WM8731 DAC 驱动: 16 位 PCM 单声道复制到左右声道, 固定 48 kHz.
// FPGA 提供 MCLK/BCLK/LRCK, WM8731 工作在 I2S 从机模式.
// clk 必须为 24.576 MHz. rst_n 为异步低有效复位, 时钟稳定后再释放.
// I2C 引脚为开漏输出, 需要外部上拉电阻. 不处理总线仲裁和时钟拉伸.
// DE10-Standard 连接 FPGA_I2C_SCL/SDA, 并由顶层令 HPS_I2C_CONTROL=0.
module dac #(
    parameter int unsigned CLK_HZ = 24_576_000
) (
    input  logic               clk,              // 模块输入时钟, 默认 24.576 MHz.
    input  logic               rst_n,            // 异步低有效复位, 释放前需保证 clk 稳定.
    input  logic signed [15:0] sample_data,      // 当前波形采样值, 16 位二补码有符号数.
    input  logic               sample_valid,     // sample_data 有效标志, 接收时需保持为高.
    output wire                sample_ready,     // 采样接收脉冲, 与 sample_valid 同高时采样被接收.
    output logic               sample_underrun,  // 缺样指示脉冲, 此帧左右声道均输出零.
    output logic               init_done,        // WM8731 初始化完成, 高电平后开始输出采样.
    output logic               init_error,       // 初始化 I2C 收到 NACK 或状态异常时锁存为高.
    output logic               aud_mclk,         // WM8731 主时钟输出, 默认 12.288 MHz.
    output logic               aud_bclk,         // I2S 位时钟输出, 默认 3.072 MHz.
    output logic               aud_daclrck,      // DAC 左右声道时钟, 默认 48 kHz, 低为左声道.
    output logic               aud_dacdat,       // I2S 串行 DAC 数据, MSB 优先.
    inout  wire                i2c_scl,          // I2C 时钟开漏接口, 需上拉电阻.
    inout  wire                i2c_sda           // I2C 数据开漏接口, 需上拉电阻.
);
    localparam int unsigned MCLK_DIV = CLK_HZ / (2 * 12_288_000);
    localparam int unsigned BCLK_DIV = CLK_HZ / (2 * 3_072_000);
    localparam int unsigned I2C_DIV  = (CLK_HZ + 4 * 100_000 - 1) / (4 * 100_000);
    localparam int unsigned FRAME_BITS = 64;

    logic [$clog2(MCLK_DIV)-1:0] mclk_count;
    logic [$clog2(BCLK_DIV)-1:0] bclk_count;
    logic [$clog2(FRAME_BITS)-1:0] frame_bit;
    logic [15:0] frame_sample;
    logic [$clog2(I2C_DIV)-1:0] i2c_count;
    logic [23:0] tx_shift;
    logic [3:0] register_index;
    logic [2:0] bit_index;
    logic [1:0] byte_index;
    logic [2:0] init_state;
    logic [19:0] delay_count;
    logic scl_low, sda_low;
    (* async_reg = "true" *) logic sda_meta, sda_sync;

    assign i2c_scl = scl_low ? 1'b0 : 1'bz;
    assign i2c_sda = sda_low ? 1'b0 : 1'bz;
    assign sample_ready = rst_n && init_done && bclk_count == BCLK_DIV - 1 &&
                          aud_bclk && frame_bit == 0;

    // 固定时钟: MCLK=12.288 MHz, BCLK=3.072 MHz, LRCK=48 kHz.
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            mclk_count <= '0;
            aud_mclk <= 1'b0;
        end else if (mclk_count == MCLK_DIV - 1) begin
            mclk_count <= '0;
            aud_mclk <= ~aud_mclk;
        end else begin
            mclk_count <= mclk_count + 1'b1;
        end
    end

    // I2S: 每个声道槽首位为延迟位, 后续 16 位按 MSB 优先发送, 其余补零.
    // 左声道 LRCK=0, 右声道 LRCK=1. 缺少样本时发送静音.
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            bclk_count <= '0;
            frame_bit <= '0;
            frame_sample <= '0;
            aud_bclk <= 1'b0;
            aud_daclrck <= 1'b1;
            aud_dacdat <= 1'b0;
            sample_underrun <= 1'b0;
        end else begin
            sample_underrun <= 1'b0;
            if (bclk_count == BCLK_DIV - 1) begin
                bclk_count <= '0;
                aud_bclk <= ~aud_bclk;
                if (aud_bclk) begin
                    frame_bit <= (frame_bit == FRAME_BITS - 1) ? '0 : frame_bit + 1'b1;
                    case (frame_bit)
                        0: begin
                            aud_daclrck <= 1'b0;
                            aud_dacdat <= 1'b0;
                            frame_sample <= (init_done && sample_valid) ? sample_data : 16'b0;
                            sample_underrun <= init_done && !sample_valid;
                        end
                        1: aud_dacdat <= frame_sample[15];
                        2: aud_dacdat <= frame_sample[14];
                        3: aud_dacdat <= frame_sample[13];
                        4: aud_dacdat <= frame_sample[12];
                        5: aud_dacdat <= frame_sample[11];
                        6: aud_dacdat <= frame_sample[10];
                        7: aud_dacdat <= frame_sample[9];
                        8: aud_dacdat <= frame_sample[8];
                        9: aud_dacdat <= frame_sample[7];
                        10: aud_dacdat <= frame_sample[6];
                        11: aud_dacdat <= frame_sample[5];
                        12: aud_dacdat <= frame_sample[4];
                        13: aud_dacdat <= frame_sample[3];
                        14: aud_dacdat <= frame_sample[2];
                        15: aud_dacdat <= frame_sample[1];
                        16: aud_dacdat <= frame_sample[0];
                        32: begin
                            aud_daclrck <= 1'b1;
                            aud_dacdat <= 1'b0;
                        end
                        33: aud_dacdat <= frame_sample[15];
                        34: aud_dacdat <= frame_sample[14];
                        35: aud_dacdat <= frame_sample[13];
                        36: aud_dacdat <= frame_sample[12];
                        37: aud_dacdat <= frame_sample[11];
                        38: aud_dacdat <= frame_sample[10];
                        39: aud_dacdat <= frame_sample[9];
                        40: aud_dacdat <= frame_sample[8];
                        41: aud_dacdat <= frame_sample[7];
                        42: aud_dacdat <= frame_sample[6];
                        43: aud_dacdat <= frame_sample[5];
                        44: aud_dacdat <= frame_sample[4];
                        45: aud_dacdat <= frame_sample[3];
                        46: aud_dacdat <= frame_sample[2];
                        47: aud_dacdat <= frame_sample[1];
                        48: aud_dacdat <= frame_sample[0];
                        default: aud_dacdat <= 1'b0;
                    endcase
                end
            end else begin
                bclk_count <= bclk_count + 1'b1;
            end
        end
    end

    // 固定初始化表: {寄存器地址[6:0], 寄存器值[8:0]}.
    function automatic logic [15:0] init_register(input logic [3:0] index);
        case (index)
            0: init_register = {7'h0f, 9'h000}; // 软件复位
            1: init_register = {7'h06, 9'h077}; // DAC 开, 输出暂时关闭
            2: init_register = {7'h05, 9'h008}; // DAC 软静音
            3: init_register = {7'h02, 9'h079}; // 左耳机音量 0 dB
            4: init_register = {7'h03, 9'h079}; // 右耳机音量 0 dB
            5: init_register = {7'h04, 9'h012}; // 选择 DAC, 输入静音
            6: init_register = {7'h07, 9'h002}; // 从机, I2S, 16 位
            7: init_register = {7'h08, 9'h000}; // 48 kHz, 12.288 MHz MCLK
            8: init_register = {7'h09, 9'h001}; // 激活数字音频接口
            9: init_register = {7'h06, 9'h067}; // 打开 DAC 输出
            10: init_register = {7'h05, 9'h000}; // 解除软静音
            default: init_register = {7'h0f, 9'h000};
        endcase
    endfunction

    // 初始化状态: 等待上电, 逐寄存器写 I2C, 最后等待模拟输出稳定.
    typedef enum logic [4:0] {
        ST_POWER_WAIT, ST_LOAD, ST_BUS_FREE, ST_START_HOLD, ST_START_LOW,
        ST_BIT_SETUP, ST_BIT_HIGH, ST_BIT_HOLD, ST_BIT_LOW,
        ST_ACK_SETUP, ST_ACK_HIGH, ST_ACK_SAMPLE, ST_ACK_LOW,
        ST_STOP_LOW, ST_STOP_HIGH, ST_STOP_RELEASE, ST_REGISTER_DONE,
        ST_SETTLE, ST_DONE, ST_ERROR
    } init_state_t;
    init_state_t init_state;
    logic nack;
    wire i2c_tick = (i2c_count == I2C_DIV - 1);

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sda_meta <= 1'b1;
            sda_sync <= 1'b1;
        end else begin
            sda_meta <= i2c_sda;
            sda_sync <= sda_meta;
        end
    end

    // 100 kHz I2C. 每个数据位包含低电平设置、高电平采样和低电平保持.
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            init_state <= ST_POWER_WAIT;
            init_done <= 1'b0;
            init_error <= 1'b0;
            register_index <= '0;
            tx_shift <= '0;
            bit_index <= 3'd7;
            byte_index <= '0;
            nack <= 1'b0;
            scl_low <= 1'b0;
            sda_low <= 1'b0;
            i2c_count <= '0;
            delay_count <= '0;
        end else begin
            if (init_state == ST_POWER_WAIT) begin
                if (delay_count == (CLK_HZ / 10) - 1) begin
                    delay_count <= '0;
                    init_state <= ST_LOAD;
                end else begin
                    delay_count <= delay_count + 1'b1;
                end
            end else if (init_state == ST_SETTLE) begin
                if (delay_count == (CLK_HZ / 10) - 1) begin
                    delay_count <= '0;
                    init_done <= 1'b1;
                    init_state <= ST_DONE;
                end else begin
                    delay_count <= delay_count + 1'b1;
                end
            end else if (init_state == ST_LOAD) begin
                tx_shift <= {7'h1a, 1'b0, init_register(register_index)};
                bit_index <= 3'd7;
                byte_index <= '0;
                nack <= 1'b0;
                scl_low <= 1'b0;
                sda_low <= 1'b0;
                init_state <= ST_BUS_FREE;
            end else if (init_state == ST_DONE || init_state == ST_ERROR) begin
                scl_low <= 1'b0;
                sda_low <= 1'b0;
            end else if (i2c_tick) begin
                i2c_count <= '0;
                case (init_state)
                    ST_BUS_FREE: begin
                        sda_low <= 1'b1;
                        init_state <= ST_START_HOLD;
                    end
                    ST_START_HOLD: begin
                        scl_low <= 1'b1;
                        init_state <= ST_START_LOW;
                    end
                    ST_START_LOW: init_state <= ST_BIT_SETUP;
                    ST_BIT_SETUP: begin
                        sda_low <= ~tx_shift[23];
                        init_state <= ST_BIT_HIGH;
                    end
                    ST_BIT_HIGH: begin
                        scl_low <= 1'b0;
                        init_state <= ST_BIT_HOLD;
                    end
                    ST_BIT_HOLD: init_state <= ST_BIT_LOW;
                    ST_BIT_LOW: begin
                        scl_low <= 1'b1;
                        tx_shift <= {tx_shift[22:0], 1'b0};
                        if (bit_index == 0) begin
                            init_state <= ST_ACK_SETUP;
                        end else begin
                            bit_index <= bit_index - 1'b1;
                            init_state <= ST_BIT_SETUP;
                        end
                    end
                    ST_ACK_SETUP: begin
                        sda_low <= 1'b0;
                        init_state <= ST_ACK_HIGH;
                    end
                    ST_ACK_HIGH: begin
                        scl_low <= 1'b0;
                        init_state <= ST_ACK_SAMPLE;
                    end
                    ST_ACK_SAMPLE: begin
                        nack <= (sda_sync !== 1'b0);
                        init_state <= ST_ACK_LOW;
                    end
                    ST_ACK_LOW: begin
                        scl_low <= 1'b1;
                        if (nack || byte_index == 2) begin
                            init_state <= ST_STOP_LOW;
                        end else begin
                            byte_index <= byte_index + 1'b1;
                            bit_index <= 3'd7;
                            init_state <= ST_BIT_SETUP;
                        end
                    end
                    ST_STOP_LOW: begin
                        sda_low <= 1'b1;
                        init_state <= ST_STOP_HIGH;
                    end
                    ST_STOP_HIGH: begin
                        scl_low <= 1'b0;
                        init_state <= ST_STOP_RELEASE;
                    end
                    ST_STOP_RELEASE: begin
                        sda_low <= 1'b0;
                        init_state <= ST_REGISTER_DONE;
                    end
                    ST_REGISTER_DONE: begin
                        if (nack) begin
                            init_error <= 1'b1;
                            init_state <= ST_ERROR;
                        end else if (register_index == 10) begin
                            delay_count <= '0;
                            init_state <= ST_SETTLE;
                        end else begin
                            register_index <= register_index + 1'b1;
                            init_state <= ST_LOAD;
                        end
                    end
                    default: begin
                        init_error <= 1'b1;
                        scl_low <= 1'b0;
                        sda_low <= 1'b0;
                        init_state <= ST_ERROR;
                    end
                endcase
            end else begin
                i2c_count <= i2c_count + 1'b1;
            end
        end
    end
endmodule
