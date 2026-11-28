`timescale 1ns/1ps
module tb_phase3_blocks;
    logic clk = 0, rst_n = 0, clear = 0, tick = 0;
    logic wave, wave_sync;
    logic [8:0] ones;
    logic [7:0] trans;

    always #10 clk = ~clk;

    test_wave_gen #(.HALF_PERIOD_CLKS(64)) wg (.clk, .rst_n, .wave_out(wave));
    sync_2ff s (.clk, .rst_n, .async_in(wave), .sync_out(wave_sync));
    ones_counter oc (.clk, .rst_n, .clear, .sample_valid(tick),
                     .sample_data(wave_sync), .ones_count(ones),
                     .transitions_count(trans));

    integer i;
    initial begin
        repeat (5) @(posedge clk);
        rst_n <= 1;
        repeat (3) @(posedge clk);
        clear <= 1; @(posedge clk); clear <= 0;
        for (i = 0; i < 256; i++) begin
            repeat (3) @(posedge clk);
            tick <= 1; @(posedge clk); tick <= 0;
        end
        repeat (2) @(posedge clk);
        $display("ones=%0d transitions=%0d", ones, trans);
        if (ones >= 120 && ones <= 136 && (trans == 15 || trans == 16))
            $display("PHASE3 BLOCKS PASSED");
        else
            $display("PHASE3 BLOCKS FAILED");
        $finish;
    end
endmodule