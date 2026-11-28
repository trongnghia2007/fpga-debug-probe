module ones_counter (
    input  logic       clk,
    input  logic       rst_n,
    input  logic       clear,
    input  logic       sample_valid,
    input  logic       sample_data,
    output logic [8:0] ones_count,
    output logic [7:0] transitions_count
);
    logic prev, have_prev;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ones_count        <= '0;
            transitions_count <= '0;
            prev              <= 1'b0;
            have_prev         <= 1'b0;
        end else if (clear) begin
            ones_count        <= '0;
            transitions_count <= '0;
            prev              <= 1'b0;
            have_prev         <= 1'b0;
        end else if (sample_valid) begin
            if (sample_data)
                ones_count <= ones_count + 1'b1;
            if (have_prev && (sample_data != prev))
                transitions_count <= transitions_count + 1'b1;
            prev      <= sample_data;
            have_prev <= 1'b1;
        end
    end
endmodule