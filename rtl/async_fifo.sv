// =============================================================================
// Module: async_fifo
// Description: Dual-Clock Asynchronous FIFO using Clifford Cummings Gray-code
//              pointer architecture with 2-FF Gray synchronizers, pessimistic
//              full/empty generation, overflow/underflow protection, and
//              embedded SymbiYosys formal verification properties.
// =============================================================================
`timescale 1ns / 1ps

module async_fifo #(
    parameter int DATA_WIDTH = 16,
    parameter int ADDR_WIDTH = 4  // Depth = 2**ADDR_WIDTH (default 16)
) (
    // Write clock domain
    input  logic                  wr_clk,
    input  logic                  wr_rst_n,
    input  logic                  wr_en,
    input  logic [DATA_WIDTH-1:0] wr_data,
    output logic                  wr_full,
    output logic                  wr_ovf,

    // Read clock domain
    input  logic                  rd_clk,
    input  logic                  rd_rst_n,
    input  logic                  rd_en,
    output logic [DATA_WIDTH-1:0] rd_data,
    output logic                  rd_empty,
    output logic                  rd_udf
);
    localparam int DEPTH = (1 << ADDR_WIDTH);

    // Dual-port memory array
    logic [DATA_WIDTH-1:0] mem [0:DEPTH-1];

    // Binary and Gray pointers (ADDR_WIDTH+1 bits)
    logic [ADDR_WIDTH:0] wbin,  wgray;
    logic [ADDR_WIDTH:0] rbin,  rgray;
    logic [ADDR_WIDTH:0] wq2_rgray;
    logic [ADDR_WIDTH:0] rq2_wgray;

    // --- Write domain pointer & full logic ---
    wire do_wr = wr_en && !wr_full;
    wire [ADDR_WIDTH:0] wbin_next  = wbin + {{ADDR_WIDTH{1'b0}}, do_wr};
    wire [ADDR_WIDTH:0] wgray_next = (wbin_next >> 1) ^ wbin_next;
    wire                wfull_val  = (wgray_next == {~wq2_rgray[ADDR_WIDTH:ADDR_WIDTH-1],
                                                      wq2_rgray[ADDR_WIDTH-2:0]});

    always_ff @(posedge wr_clk or negedge wr_rst_n) begin
        if (!wr_rst_n) begin
            wbin    <= '0;
            wgray   <= '0;
            wr_full <= 1'b0;
            wr_ovf  <= 1'b0;
        end else begin
            if (do_wr) begin
                mem[wbin[ADDR_WIDTH-1:0]] <= wr_data;
            end
            wbin    <= wbin_next;
            wgray   <= wgray_next;
            wr_full <= wfull_val;
            wr_ovf  <= wr_en && wr_full;
        end
    end

    // Synchronize read Gray pointer -> write domain
    sync_2ff #(.WIDTH(ADDR_WIDTH + 1)) u_sync_r2w (
        .dst_clk   (wr_clk),
        .dst_rst_n (wr_rst_n),
        .async_in  (rgray),
        .sync_out  (wq2_rgray)
    );

    // --- Read domain pointer & empty logic ---
    wire do_rd = rd_en && !rd_empty;
    wire [ADDR_WIDTH:0] rbin_next  = rbin + {{ADDR_WIDTH{1'b0}}, do_rd};
    wire [ADDR_WIDTH:0] rgray_next = (rbin_next >> 1) ^ rbin_next;
    wire                rempty_val = (rgray_next == rq2_wgray);

    // FWFT combinational read from current read address
    assign rd_data = mem[rbin[ADDR_WIDTH-1:0]];

    always_ff @(posedge rd_clk or negedge rd_rst_n) begin
        if (!rd_rst_n) begin
            rbin     <= '0;
            rgray    <= '0;
            rd_empty <= 1'b1;
            rd_udf   <= 1'b0;
        end else begin
            rbin     <= rbin_next;
            rgray    <= rgray_next;
            rd_empty <= rempty_val;
            rd_udf   <= rd_en && rd_empty;
        end
    end

    // Synchronize write Gray pointer -> read domain
    sync_2ff #(.WIDTH(ADDR_WIDTH + 1)) u_sync_w2r (
        .dst_clk   (rd_clk),
        .dst_rst_n (rd_rst_n),
        .async_in  (wgray),
        .sync_out  (rq2_wgray)
    );

`ifdef FORMAL
    // Formal verification under arbitrary multi-clock stepping (sby multiclock/global clock)
    (* gclk *) reg gclk;
    reg f_past_valid = 1'b0;
    always @(posedge gclk) f_past_valid <= 1'b1;

    always @(*) begin
        if (!f_past_valid) begin
            assume(!wr_rst_n);
            assume(!rd_rst_n);
        end
        // Synchronous release of both resets for clean formal initialization
        assume(wr_rst_n == rd_rst_n);
    end

    // True occupancy computed from binary pointers
    wire [ADDR_WIDTH:0] f_fill = wbin - rbin;

    always @(posedge gclk) begin
        if (f_past_valid && wr_rst_n && rd_rst_n) begin
            // Fundamental FIFO non-overflow / non-underflow invariant across ALL clock ratios!
            assert(f_fill <= DEPTH);
            // Gray-code 1-bit transition property on write pointer
            if ($rose(wr_clk) && $past(wr_rst_n)) begin
                assert((wgray == $past(wgray)) || $onehot(wgray ^ $past(wgray)));
            end
            // Gray-code 1-bit transition property on read pointer
            if ($rose(rd_clk) && $past(rd_rst_n)) begin
                assert((rgray == $past(rgray)) || $onehot(rgray ^ $past(rgray)));
            end
        end
    end
`endif

endmodule
