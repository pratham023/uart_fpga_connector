`timescale 1ns/1ps
`default_nettype none

module uart #(
    parameter integer CLK_HZ = 50_000_000,
    parameter integer BAUD   = 115_200
) (
    input  wire        clk,
    input  wire        rst,       // Active high, synchronous
    input  wire  [7:0] tx_data,
    input  wire        tx_valid,  // Accept a byte when tx_valid && tx_ready
    output wire        tx_ready,
    output reg         tx,        // Serial output
    input  wire        rx,        // Serial input
    output reg   [7:0] rx_data,
    output reg         rx_valid,  // High for one clock after a good byte
    output reg         frame_error // High for one clock on a low stop bit
);

    function integer counter_width;
        input integer cycles;
        integer top;
        begin
            top = cycles - 1;
            counter_width = 1;
            while (top > 1) begin
                top = top >> 1;
                counter_width = counter_width + 1;
            end
        end
    endfunction

    localparam integer CLKS_PER_BIT = (BAUD > 0) ? (CLK_HZ + BAUD/2) / BAUD : 0;
    localparam integer W = counter_width(CLKS_PER_BIT);
    localparam integer FULL_LOAD = CLKS_PER_BIT - 1;
    localparam integer HALF_LOAD = CLKS_PER_BIT/2 - 1;

    initial begin
        if (CLK_HZ <= 0 || BAUD <= 0 || CLKS_PER_BIT < 8) begin
            $display("FAIL  Choose positive parameters with at least 8 clocks per bit");
            $finish;
        end
    end

    localparam [1:0] IDLE  = 2'b00,
                     START = 2'b01,
                     DATA  = 2'b10,
                     STOP  = 2'b11;

    reg [1:0] tx_state, rx_state;
    reg [W-1:0] tx_count, rx_count;
    reg [2:0] tx_index, rx_index;
    reg [7:0] tx_buffer, rx_buffer;

    assign tx_ready = (tx_state == IDLE) && !rst;

    always @(posedge clk) begin
        if (rst) begin
            tx_state  <= IDLE;
            tx        <= 1'b1;
            tx_count  <= 0;
            tx_index  <= 0;
            tx_buffer <= 0;
        end else if (tx_state == IDLE) begin
            if (tx_valid && tx_ready) begin
                tx_buffer <= tx_data;
                tx        <= 1'b0;         
                tx_count  <= FULL_LOAD[W-1:0];
                tx_index  <= 0;
                tx_state  <= START;
            end
        end else if (tx_count != 0) begin
            tx_count <= tx_count - 1'b1;   
        end else begin
            tx_count <= FULL_LOAD[W-1:0];
            case (tx_state)
                START: begin
                    tx       <= tx_buffer[0];
                    tx_state <= DATA;
                end
                DATA: begin
                    if (tx_index == 7) begin
                        tx       <= 1'b1;  
                        tx_state <= STOP;
                    end else begin
                        tx_index <= tx_index + 1'b1;
                        tx       <= tx_buffer[tx_index + 1'b1];
                    end
                end
                STOP: tx_state <= IDLE;   
                default: begin
                    tx_state <= IDLE;
                    tx       <= 1'b1;
                end
            endcase
        end
    end

    (* ASYNC_REG = "TRUE" *) reg rx_meta, rx_sync;
    reg rx_previous;
    always @(posedge clk) begin
        if (rst) begin
            rx_meta     <= 1'b1;
            rx_sync     <= 1'b1;
            rx_previous <= 1'b1;
        end else begin
            rx_meta     <= rx;
            rx_sync     <= rx_meta;
            rx_previous <= rx_sync;
        end
    end

    always @(posedge clk) begin
        if (rst) begin
            rx_state    <= IDLE;
            rx_count    <= 0;
            rx_index    <= 0;
            rx_buffer   <= 0;
            rx_data     <= 0;
            rx_valid    <= 1'b0;
            frame_error <= 1'b0;
        end else begin
            rx_valid    <= 1'b0;
            frame_error <= 1'b0;
            if (rx_state == IDLE) begin
                if (rx_previous && !rx_sync) begin
                    rx_state <= START;
                    rx_count <= HALF_LOAD[W-1:0];
                end
            end else if (rx_count != 0) begin
                rx_count <= rx_count - 1'b1;
            end else begin
                rx_count <= FULL_LOAD[W-1:0];
                case (rx_state)
                    START: begin
                        if (!rx_sync) begin
                            rx_index <= 0;
                            rx_state <= DATA;
                        end else begin
                            rx_state <= IDLE; 
                        end
                    end
                    DATA: begin
                        rx_buffer[rx_index] <= rx_sync;
                        if (rx_index == 7)
                            rx_state <= STOP;
                        else
                            rx_index <= rx_index + 1'b1;
                    end
                    STOP: begin
                        if (rx_sync) begin
                            rx_data  <= rx_buffer;
                            rx_valid <= 1'b1;
                        end else begin
                            frame_error <= 1'b1;
                        end
                        rx_state <= IDLE;
                    end
                    default: rx_state <= IDLE;
                endcase
            end
        end
    end
endmodule

`default_nettype wire
