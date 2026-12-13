# UART interface and compatibility

Design under test: the `uart` top level shipped with OpenROAD-flow-scripts
(originally verilog-uart by Alex Forencich), with `DATA_WIDTH = 8`.
There is no register map. The only setting is the `prescale` input.

## Ports

| Port | Direction | Width | Meaning |
|---|---|---|---|
| `clk` | in | 1 | Clock, rising edge |
| `rst` | in | 1 | Synchronous reset, active high |
| `s_axis_tdata` | in | 8 | Byte to transmit |
| `s_axis_tvalid` | in | 1 | Transmit byte is valid |
| `s_axis_tready` | out | 1 | Transmitter accepts the byte |
| `m_axis_tdata` | out | 8 | Received byte |
| `m_axis_tvalid` | out | 1 | Received byte is valid |
| `m_axis_tready` | in | 1 | Consumer accepts the byte |
| `rxd` | in | 1 | Serial input, idle high |
| `txd` | out | 1 | Serial output, idle high |
| `tx_busy` | out | 1 | Transmitter is sending |
| `rx_busy` | out | 1 | Receiver is receiving |
| `rx_overrun_error` | out | 1 | One-clock pulse: unread byte was overwritten |
| `rx_frame_error` | out | 1 | One-clock pulse: stop bit was low |
| `prescale` | in | 16 | One bit = `prescale x 8` clocks. `prescale = f_clk / (8 x baud)`, at least 1 |

## Serial frame

1 start bit (low), 8 data bits (least significant first), 1 stop bit (high).
No parity and no hardware flow control.

## Compatibility statement

The serial side follows asynchronous 8-N-1 framing. The byte side follows the
AXI4-Stream `TVALID`/`TREADY` handshake, using only `TDATA`, `TVALID` and
`TREADY`. Deviations and notes:

1. The receiver overwrites `m_axis_tdata` when a new byte arrives while
   `m_axis_tvalid` is high and not yet accepted. AXI4-Stream requires the data
   to stay stable until the handshake. `rx_overrun_error` pulses when this happens.
2. Reset is `rst`, active high, not AXI's active-low `ARESETn`.
3. Between back-to-back bytes the stop bit lasts one clock longer than
   `prescale x 8` (161 clocks per frame at `prescale = 2`).
4. The transmitter can capture a waiting byte one clock before the handshake
   edge, so hold `tdata` and `tvalid` until both `tvalid` and `tready` are high.
