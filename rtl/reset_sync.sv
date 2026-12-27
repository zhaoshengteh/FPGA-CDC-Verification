// =============================================================================
// Module: reset_sync
// Description: Asynchronous-assert, synchronous-deassert 2-FF reset bridge.
//              Guarantees immediate reset entry even if clk is stopped, and
//              metastability-safe reset release synchronous to posedge clk.
// =============================================================================
`timescale 1ns / 1ps

module reset_sync (
    input  logic clk,
    input  logic async_rst_n,
    output logic sync_rst_n
);
    /* verilator lint_off SYNCASYNCNET */
    (* ASYNC_REG = "TRUE" *)
    (* altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS; -name PRESERVE_REGISTER ON" *)
    logic [1:0] rst_pipe;
    /* verilator lint_on SYNCASYNCNET */

    always_ff @(posedge clk or negedge async_rst_n) begin
        if (!async_rst_n) begin
            rst_pipe <= 2'b00;
        end else begin
            rst_pipe <= {rst_pipe[0], 1'b1};
        end
    end

    assign sync_rst_n = rst_pipe[1];

endmodule
