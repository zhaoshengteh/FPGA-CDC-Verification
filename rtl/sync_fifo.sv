// =============================================================================
// Module: sync_fifo
// Description: Parameterized Synchronous FIFO with overflow/underflow guards
//              and embedded SymbiYosys formal verification invariants.
// =============================================================================
`timescale 1ns / 1ps

module sync_fifo #(
    parameter int DATA_WIDTH = 16,
    parameter int ADDR_WIDTH = 4  // Depth = 2**ADDR_WIDTH
) (
    input  logic                   clk,
    input  logic                   rst_n,
    input  logic                   wr_en,
    input  logic [DATA_WIDTH-1:0]  wr_data,
    output logic                   full,
    output logic                   wr_ovf,

    input  logic                   rd_en,
    output logic [DATA_WIDTH-1:0]  rd_data,
    output logic                   empty,
    output logic                   rd_udf,

    output logic [ADDR_WIDTH:0]    count
);
    localparam int DEPTH = (1 << ADDR_WIDTH);

    logic [DATA_WIDTH-1:0] mem [0:DEPTH-1];
    logic [ADDR_WIDTH:0]   wr_ptr;
    logic [ADDR_WIDTH:0]   rd_ptr;

    wire do_wr = wr_en && !full;
    wire do_rd = rd_en && !empty;

    assign count   = wr_ptr - rd_ptr;
    assign empty   = (wr_ptr == rd_ptr);
    assign full    = (wr_ptr[ADDR_WIDTH] != rd_ptr[ADDR_WIDTH]) &&
                     (wr_ptr[ADDR_WIDTH-1:0] == rd_ptr[ADDR_WIDTH-1:0]);
    assign rd_data = mem[rd_ptr[ADDR_WIDTH-1:0]];

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wr_ptr <= '0;
            rd_ptr <= '0;
            wr_ovf <= 1'b0;
            rd_udf <= 1'b0;
        end else begin
            if (do_wr) begin
                mem[wr_ptr[ADDR_WIDTH-1:0]] <= wr_data;
                wr_ptr                      <= wr_ptr + 1'b1;
            end
            if (do_rd) begin
                rd_ptr <= rd_ptr + 1'b1;
            end
            wr_ovf <= wr_en && full;
            rd_udf <= rd_en && empty;
        end
    end

`ifdef FORMAL
    reg f_past_valid = 1'b0;
    always @(posedge clk) f_past_valid <= 1'b1;
    always @(*) begin
        if (!f_past_valid) assume(!rst_n);
    end

    // Core safety invariants
    always @(posedge clk) begin
        if (rst_n) begin
            assert(count <= DEPTH);
            assert(!(full && empty));
            assert(full  == (count == DEPTH));
            assert(empty == (count == 0));
        end
        if (f_past_valid && rst_n && $past(rst_n)) begin
            // Overflow write must not alter wr_ptr
            if ($past(wr_en && full))  assert(wr_ptr == $past(wr_ptr));
            // Underflow read must not alter rd_ptr
            if ($past(rd_en && empty)) assert(rd_ptr == $past(rd_ptr));
        end
    end

    // Symbolic 2-word ordering proof (classic formal FIFO contract)
    (* anyconst *) logic [ADDR_WIDTH:0]   f_addr1;
    wire           [ADDR_WIDTH:0]         f_addr2 = f_addr1 + 1'b1;
    (* anyconst *) logic [DATA_WIDTH-1:0] f_data1;
    (* anyconst *) logic [DATA_WIDTH-1:0] f_data2;
    logic [1:0] f_state;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            f_state <= 2'd0;
        end else begin
            case (f_state)
                2'd0: if (do_wr && wr_ptr == f_addr1 && wr_data == f_data1) f_state <= 2'd1;
                2'd1: if (do_rd && rd_ptr == f_addr1) f_state <= 2'd0;
                      else if (do_wr && wr_ptr == f_addr2 && wr_data == f_data2) f_state <= 2'd2;
                2'd2: if (do_rd && rd_ptr == f_addr1) begin
                          assert(rd_data == f_data1);
                          f_state <= 2'd3;
                      end
                2'd3: if (do_rd && rd_ptr == f_addr2) begin
                          assert(rd_data == f_data2);
                          f_state <= 2'd0;
                      end
            endcase
        end
    end
`endif

endmodule
