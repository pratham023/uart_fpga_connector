module uart_tx #(parameter int CLKS_PER_BIT = 434) (//50 MHz, 115200 baud rate
  input logic clk, rst,
  input logic valid,
  input logic [7:0] data,
  output logic ready,
  output logic tx
);

  typedef enum logic [1:0] {IDLE, START, DATA, STOP} state_t;
  state_t, state;
