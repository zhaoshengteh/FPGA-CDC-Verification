// =============================================================================
// Module: sync_2ff
// Description: Two-Flip-Flop CDC Synchronizer with vendor placement attributes
//              (Vivado ASYNC_REG and Quartus SYNCHRONIZER_IDENTIFICATION) to
//              maximize metastability settling time (MTBF).
//              NOTE: Multi-bit widths (WIDTH > 1) must ONLY be used for
//              unit-distance codes such as Gray-coded pointers!
// =============================================================================
`timescale 1ns / 1ps

module sync_2ff #(
    parameter int              WIDTH     = 1,
    parameter logic [WIDTH-1:0] RESET_VAL = '0
) (
    input  logic             dst_clk,
    input  logic             dst_rst_n,
    input  logic [WIDTH-1:0] async_in,
    output logic [WIDTH-1:0] sync_out
);
    (* ASYNC_REG = "TRUE" *)
    (* altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS; -name DONT_MERGE_REGISTER ON; -name PRESERVE_REGISTER ON" *)
    logic [WIDTH-1:0] stage1_ff;

    (* ASYNC_REG = "TRUE" *)
    (* altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS; -name DONT_MERGE_REGISTER ON; -name PRESERVE_REGISTER ON" *)
    logic [WIDTH-1:0] stage2_ff;

    always_ff @(posedge dst_clk or negedge dst_rst_n) begin
        if (!dst_rst_n) begin
            stage1_ff <= RESET_VAL;
            stage2_ff <= RESET_VAL;
        end else begin
            stage1_ff <= async_in;
            stage2_ff <= stage1_ff;
        end
    end

    assign sync_out = stage2_ff;

endmodule
