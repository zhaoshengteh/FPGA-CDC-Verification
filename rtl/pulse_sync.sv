// =============================================================================
// Module: pulse_sync
// Description: Closed-loop Toggle + Acknowledge Handshake Pulse Synchronizer.
//              Safely transfers a single-cycle pulse across arbitrary clock
//              ratios (fast-to-slow or slow-to-fast) without pulse loss.
//              Asserts src_busy until the destination acknowledges receipt.
// =============================================================================
`timescale 1ns / 1ps

module pulse_sync (
    input  logic src_clk,
    input  logic src_rst_n,
    input  logic src_pulse,
    output logic src_busy,

    input  logic dst_clk,
    input  logic dst_rst_n,
    output logic dst_pulse
);
    // Source domain: toggle FF when src_pulse arrives and not busy
    logic src_toggle;
    logic src_ack_sync;

    assign src_busy = (src_toggle != src_ack_sync);

    always_ff @(posedge src_clk or negedge src_rst_n) begin
        if (!src_rst_n) begin
            src_toggle <= 1'b0;
        end else if (src_pulse && !src_busy) begin
            src_toggle <= ~src_toggle;
        end
    end

    // Synchronize toggle from src -> dst
    logic dst_toggle_sync;
    sync_2ff #(.WIDTH(1)) u_sync_req (
        .dst_clk   (dst_clk),
        .dst_rst_n (dst_rst_n),
        .async_in  (src_toggle),
        .sync_out  (dst_toggle_sync)
    );

    // Destination domain: edge detect on synchronized toggle -> 1-cycle pulse
    logic dst_toggle_prev;
    always_ff @(posedge dst_clk or negedge dst_rst_n) begin
        if (!dst_rst_n) begin
            dst_toggle_prev <= 1'b0;
            dst_pulse       <= 1'b0;
        end else begin
            dst_toggle_prev <= dst_toggle_sync;
            dst_pulse       <= (dst_toggle_sync ^ dst_toggle_prev);
        end
    end

    // Synchronize acknowledge toggle back from dst -> src
    sync_2ff #(.WIDTH(1)) u_sync_ack (
        .dst_clk   (src_clk),
        .dst_rst_n (src_rst_n),
        .async_in  (dst_toggle_prev),
        .sync_out  (src_ack_sync)
    );

endmodule
