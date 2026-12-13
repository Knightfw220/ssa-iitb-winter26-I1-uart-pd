// SPDX-License-Identifier: Apache-2.0
// RTL regression F1-F6 for the ORFS UART. Add +dump to write a VCD.
`timescale 1ns / 1ps

module tb_uart;
    localparam [15:0] PRESCALE = 2;
    localparam integer BIT = PRESCALE * 8;      // clocks per UART bit

    reg        clk = 0, rst = 1;
    reg  [7:0] s_data = 0;
    reg        s_valid = 0;
    reg        m_ready = 0;
    reg        rxd_drv = 1;
    reg        loopback = 0;
    wire       s_ready, m_valid, txd, tx_busy, rx_busy, overrun, frame_err;
    wire [7:0] m_data;
    wire       rxd = loopback ? txd : rxd_drv;

    uart dut (
        .clk(clk), .rst(rst),
        .s_axis_tdata(s_data), .s_axis_tvalid(s_valid), .s_axis_tready(s_ready),
        .m_axis_tdata(m_data), .m_axis_tvalid(m_valid), .m_axis_tready(m_ready),
        .rxd(rxd), .txd(txd),
        .tx_busy(tx_busy), .rx_busy(rx_busy),
        .rx_overrun_error(overrun), .rx_frame_error(frame_err),
        .prescale(PRESCALE)
    );

    always #5 clk = ~clk;

    // The error flags last one clock, so count them continuously.
    integer overrun_count = 0, frame_count = 0;
    always @(posedge clk) begin
        if (overrun === 1'b1)   overrun_count = overrun_count + 1;
        if (frame_err === 1'b1) frame_count = frame_count + 1;
    end

    integer errors = 0, errors_before = 0;

    task check(input ok, input [8*48-1:0] what);
        if (ok !== 1'b1) begin
            errors = errors + 1;
            $display("  error at %0t ps: %0s", $time, what);
        end
    endtask

    task result(input [8*24-1:0] name);
        begin
            $display("%0s: %0s", name, (errors == errors_before) ? "PASS" : "FAIL");
            errors_before = errors;
        end
    endtask

    task reset;
        begin
            @(negedge clk);
            rst = 1; s_valid = 0; m_ready = 0; rxd_drv = 1; loopback = 0;
            repeat (4) @(negedge clk);
            rst = 0;
            @(negedge clk);
            overrun_count = 0; frame_count = 0;
        end
    endtask

    // Hand one byte to the transmitter with a valid/ready handshake.
    task send(input [7:0] d);
        begin
            @(negedge clk);
            s_data = d; s_valid = 1;
            @(posedge clk);
            while (s_ready !== 1'b1) @(posedge clk);
            @(negedge clk);
            s_valid = 0;
        end
    endtask

    // Drive one serial frame into rxd. good_stop = 0 gives a low stop bit.
    task drive_frame(input [7:0] d, input good_stop);
        integer k;
        begin
            @(negedge clk);
            rxd_drv = 0;
            repeat (BIT) @(negedge clk);
            for (k = 0; k < 8; k = k + 1) begin
                rxd_drv = d[k];
                repeat (BIT) @(negedge clk);
            end
            rxd_drv = good_stop;
            repeat (BIT * 3 / 4) @(negedge clk);   // covers the sample point
            rxd_drv = 1;
            repeat (BIT) @(negedge clk);
        end
    endtask

    integer    i, c, mismatches, received, seed;
    reg  [8:0] frame;
    reg  [7:0] d;

    initial begin
        if ($test$plusargs("dump")) begin
            $dumpfile("tb_uart.vcd");
            $dumpvars(0, tb_uart);
        end

        // F1: reset state
        repeat (4) @(negedge clk);
        check(txd === 1'b1, "txd not high in reset");
        check(tx_busy === 1'b0 && rx_busy === 1'b0, "busy high in reset");
        check(m_valid === 1'b0, "output valid in reset");
        reset;
        check(txd === 1'b1 && tx_busy === 1'b0 && rx_busy === 1'b0, "not idle after reset");
        check(m_valid === 1'b0, "output valid after reset");
        result("F1 reset");

        // F2: transmit one byte, checking txd on every clock
        reset;
        frame = {8'h35, 1'b0};
        fork
            send(8'h35);
            begin
                @(negedge txd);
                for (i = 0; i < 9; i = i + 1)
                    for (c = 0; c < BIT; c = c + 1) begin
                        @(negedge clk);
                        check(txd === frame[i], "wrong start or data bit");
                    end
                for (c = 0; c < BIT; c = c + 1) begin
                    @(negedge clk);
                    check(txd === 1'b1, "stop bit not high");
                end
            end
        join
        repeat (3) @(negedge clk);
        check(tx_busy === 1'b0 && txd === 1'b1, "transmitter not idle");
        result("F2 transmit");

        // F3: receive one byte
        reset;
        drive_frame(8'hA6, 1'b1);
        check(m_valid === 1'b1, "no received byte");
        check(m_data === 8'hA6, "wrong received byte");
        check(frame_count == 0 && overrun_count == 0, "unexpected error flag");
        m_ready = 1; @(negedge clk); m_ready = 0;
        check(m_valid === 1'b0, "valid stays high after accept");
        result("F3 receive");

        // F4: loopback, 256 random bytes
        reset;
        loopback = 1;
        seed = 2026; mismatches = 0; received = 0;
        for (i = 0; i < 256; i = i + 1) begin
            d = $random(seed);
            fork
                send(d);
                begin
                    wait (m_valid === 1'b1);
                    @(negedge clk);
                    if (m_data !== d) mismatches = mismatches + 1;
                    received = received + 1;
                    m_ready = 1; @(negedge clk); m_ready = 0;
                end
            join
        end
        $display("  loopback: %0d bytes received, %0d mismatches", received, mismatches);
        check(received == 256 && mismatches == 0, "loopback failed");
        check(frame_count == 0 && overrun_count == 0, "unexpected error flag");
        result("F4 loopback");

        // F5: low stop bit sets rx_frame_error, then the receiver recovers
        reset;
        drive_frame(8'h5A, 1'b0);
        repeat (2 * BIT) @(negedge clk);
        check(frame_count == 1, "frame error not flagged once");
        check(m_valid === 1'b0, "bad frame was delivered");
        drive_frame(8'hC3, 1'b1);
        check(m_valid === 1'b1 && m_data === 8'hC3, "no recovery after bad frame");
        result("F5 framing error");

        // F6: second byte while the first is unread sets rx_overrun_error
        reset;
        drive_frame(8'h11, 1'b1);
        check(overrun_count == 0, "early overrun");
        drive_frame(8'h22, 1'b1);
        check(overrun_count == 1, "overrun not flagged once");
        check(m_valid === 1'b1 && m_data === 8'h22, "new byte did not replace old");
        result("F6 overrun");

        if (errors == 0) $display("ALL TESTS PASSED");
        else             $display("%0d ERRORS", errors);
        $finish;
    end

    initial begin                                   // watchdog
        #5000000;
        $display("FAIL: timeout");
        $finish;
    end
endmodule
