// SPDX-License-Identifier: Apache-2.0
// Day-0 check: send one byte and verify the txd waveform clock by clock.
`timescale 1ns / 1ps

module tb_tx_byte;
    localparam [15:0] PRESCALE = 2;
    localparam integer BIT_CLKS = PRESCALE * 8;   // one bit = prescale x 8 clocks
    localparam [7:0] DATA = 8'h35;

    reg        clk = 0;
    reg        rst = 1;
    reg  [7:0] s_axis_tdata = 0;
    reg        s_axis_tvalid = 0;
    wire       s_axis_tready, txd, tx_busy;

    reg  [9:0] frame;
    integer    i, c, errors = 0;

    always #5 clk = ~clk;   // 100 MHz

    uart dut (
        .clk(clk), .rst(rst),
        .s_axis_tdata(s_axis_tdata), .s_axis_tvalid(s_axis_tvalid),
        .s_axis_tready(s_axis_tready),
        .m_axis_tdata(), .m_axis_tvalid(), .m_axis_tready(1'b1),
        .rxd(1'b1), .txd(txd),
        .tx_busy(tx_busy), .rx_busy(),
        .rx_overrun_error(), .rx_frame_error(),
        .prescale(PRESCALE)
    );

    initial begin
        $dumpfile("tb_tx_byte.vcd");
        $dumpvars(0, tb_tx_byte);

        frame = {1'b1, DATA, 1'b0};   // {stop, data, start}, sent from bit 0

        repeat (5) @(negedge clk);
        rst = 0;
        s_axis_tdata  = DATA;
        s_axis_tvalid = 1;

        @(negedge txd);               // start bit begins
        s_axis_tvalid = 0;

        for (i = 0; i < 10; i = i + 1)
            for (c = 0; c < BIT_CLKS; c = c + 1) begin
                @(negedge clk);
                if (txd !== frame[i]) begin
                    errors = errors + 1;
                    $display("Mismatch: bit %0d clock %0d txd=%b expected %b",
                             i, c, txd, frame[i]);
                end
            end

        repeat (3) @(negedge clk);
        if (tx_busy !== 1'b0 || txd !== 1'b1) begin
            errors = errors + 1;
            $display("Line did not return to idle");
        end

        if (errors == 0) $display("PASS: sent 0x%h correctly", DATA);
        else             $display("FAIL: %0d errors", errors);
        $finish;
    end

    initial begin                     // watchdog
        #100000;
        $display("FAIL: timeout");
        $finish;
    end
endmodule