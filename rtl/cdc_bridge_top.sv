// =============================================================================
// Module: cdc_bridge_top
// Description: Integrated Multi-Clock CDC Subsystem uniting reset_sync (for
//              both domains), async_fifo (high-throughput Gray-code data CDC),
//              pulse_sync (closed-loop event handshake), and sync_2ff (status).
// =============================================================================
`timescale 1ns / 1ps

module cdc_bridge_top #(
    parameter int DATA_WIDTH = 16,
    parameter int ADDR_WIDTH = 4
) (
    input  logic                  async_rst_n,

    // Source clock domain
    input  logic                  src_clk,
    input  logic                  src_wr_en,
    input  logic [DATA_WIDTH-1:0] src_wr_data,
    output logic                  src_full,
    output logic                  src_ovf,
    input  logic                  src_event_pulse,
    output logic                  src_event_busy,
    output logic                  src_dst_ready_sync,

    // Destination clock domain
    input  logic                  dst_clk,
    input  logic                  dst_rd_en,
    output logic [DATA_WIDTH-1:0] dst_rd_data,
    output logic                  dst_empty,
    output logic                  dst_udf,
    output logic                  dst_event_pulse,
    input  logic                  dst_ready_flag
);
    logic src_rst_n;
    logic dst_rst_n;

    reset_sync u_rst_src (
        .clk         (src_clk),
        .async_rst_n (async_rst_n),
        .sync_rst_n  (src_rst_n)
    );

    reset_sync u_rst_dst (
        .clk         (dst_clk),
        .async_rst_n (async_rst_n),
        .sync_rst_n  (dst_rst_n)
    );

    async_fifo #(
        .DATA_WIDTH (DATA_WIDTH),
        .ADDR_WIDTH (ADDR_WIDTH)
    ) u_async_fifo (
        .wr_clk   (src_clk),
        .wr_rst_n (src_rst_n),
        .wr_en    (src_wr_en),
        .wr_data  (src_wr_data),
        .wr_full  (src_full),
        .wr_ovf   (src_ovf),
        .rd_clk   (dst_clk),
        .rd_rst_n (dst_rst_n),
        .rd_en    (dst_rd_en),
        .rd_data  (dst_rd_data),
        .rd_empty (dst_empty),
        .rd_udf   (dst_udf)
    );

    pulse_sync u_pulse_sync (
        .src_clk   (src_clk),
        .src_rst_n (src_rst_n),
        .src_pulse (src_event_pulse),
        .src_busy  (src_event_busy),
        .dst_clk   (dst_clk),
        .dst_rst_n (dst_rst_n),
        .dst_pulse (dst_event_pulse)
    );

    sync_2ff #(.WIDTH(1)) u_status_sync (
        .dst_clk   (src_clk),
        .dst_rst_n (src_rst_n),
        .async_in  (dst_ready_flag),
        .sync_out  (src_dst_ready_sync)
    );

endmodule
