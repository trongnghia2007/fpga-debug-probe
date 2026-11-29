module sample_tick_gen #(
    parameter int CLK_HZ = 50_000_000
) (
    input  logic       clk,
    input  logic       rst_n,
    input  logic [1:0] rate_sel,
    output logic       tick
);

    localparam int MAX_1K   = CLK_HZ / 1_000     - 1;
    localparam int MAX_10K  = CLK_HZ / 10_000    - 1;
    localparam int MAX_100K = CLK_HZ / 100_000   - 1;
    localparam int MAX_1M   = CLK_HZ / 1_000_000 - 1;

    logic [15:0] count_max;
    logic [15:0] count;

    always_comb begin
        case (rate_sel)
            2'b00:   count_max = MAX_1K[15:0];
            2'b01:   count_max = MAX_10K[15:0];
            2'b10:   count_max = MAX_100K[15:0];
            default: count_max = MAX_1M[15:0];
        endcase
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            count <= '0;
            tick  <= 1'b0;
        end else if (count >= count_max) begin
            count <= '0;
            tick  <= 1'b1;
        end else begin
            count <= count + 1'b1;
            tick  <= 1'b0;
        end
    end

endmodule