module test_wave_gen #(
    parameter int HALF_PERIOD_CLKS = 800_000
) (
    input  logic clk,
    input  logic rst_n,
    output logic wave_out
);
    logic [$clog2(HALF_PERIOD_CLKS)-1:0] cnt;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cnt      <= '0;
            wave_out <= 1'b0;
        end else if (cnt == HALF_PERIOD_CLKS - 1) begin
            cnt      <= '0;
            wave_out <= ~wave_out;
        end else begin
            cnt <= cnt + 1'b1;
        end
    end
endmodule