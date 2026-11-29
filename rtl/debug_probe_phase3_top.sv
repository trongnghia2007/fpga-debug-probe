module debug_probe_phase3_top (
    input  logic       MAX10_CLK1_50,
    input  logic       KEY0,
    input  logic       KEY1,
    input  logic       ROW_0,
    input  logic       SW0,
    input  logic       SW1,
	 input  logic       SW2,
	 input  logic       SW3,
	 input  logic       SW4,
    input  logic       GPIO_1,

    output logic       GPIO_3,
    output logic       LEDR0,
    output logic       LEDR1,
    output logic [6:0] HEX0,
    output logic [6:0] HEX1
);

    logic [25:0] count;

    logic key1_pressed_raw;
    logic key1_pressed_sync;
    logic key1_pressed_clean;

    logic tick_1ms;
    logic press_pulse;
    logic [7:0] press_count;

    logic trigger_in;
    logic trigger_sync;
    logic trigger_rise_pulse;

    logic arm_event;
    logic trigger_event;

    logic [1:0] capture_state;
    logic capture_armed;
    logic capture_capturing;
    logic capture_done;

    logic       sample_we;
    logic [7:0] write_addr;
    logic [8:0] samples_written;

    logic       gpio_sync;
    logic       sample_data;

    logic [7:0] read_addr;
    logic       read_data;

    logic [8:0] ones_count;
    logic [7:0] transitions_count;

    logic [3:0] hex0_value;
    logic [3:0] hex1_value;
    logic [7:0] stats_value;
	 
	 logic [1:0] rate_sel_sync;
	 logic tick_sample;
	 
	 logic trig_src_sync;
	logic gpio_rise_pulse;
	logic trigger_pulse_sel;

    assign key1_pressed_raw = ~KEY1;
    assign trigger_in       = ~ROW_0;

    sync_2ff u_key1_sync (
        .clk      (MAX10_CLK1_50),
        .rst_n    (KEY0),
        .async_in (key1_pressed_raw),
        .sync_out (key1_pressed_sync)
    );

    clock_enable #(
        .CLK_HZ  (50_000_000),
        .TICK_HZ (1_000)
    ) u_tick_1ms (
        .clk   (MAX10_CLK1_50),
        .rst_n (KEY0),
        .tick  (tick_1ms)
    );

    debounce #(
        .STABLE_TICKS (10)
    ) u_key1_debounce (
        .clk       (MAX10_CLK1_50),
        .rst_n     (KEY0),
        .tick      (tick_1ms),
        .noisy_in  (key1_pressed_sync),
        .clean_out (key1_pressed_clean)
    );

    edge_detect u_key1_edge (
        .clk       (MAX10_CLK1_50),
        .rst_n     (KEY0),
        .level_in  (key1_pressed_clean),
        .pulse_out (press_pulse)
    );

    sync_2ff u_trigger_sync (
        .clk      (MAX10_CLK1_50),
        .rst_n    (KEY0),
        .async_in (trigger_in),
        .sync_out (trigger_sync)
    );

    edge_detect u_trigger_edge (
        .clk       (MAX10_CLK1_50),
        .rst_n     (KEY0),
        .level_in  (trigger_sync),
        .pulse_out (trigger_rise_pulse)
    );

    assign arm_event =
        press_pulse && (capture_state == 2'd0);

    assign trigger_event = trigger_pulse_sel && (capture_state == 2'd1);

    // Phase 3: sóng thử ra GPIO_3, nối vòng sang GPIO_1.
    test_wave_gen #(
        .HALF_PERIOD_CLKS (800_000)
    ) u_test_wave (
        .clk      (MAX10_CLK1_50),
        .rst_n    (KEY0),
        .wave_out (GPIO_3)
    );

    // Phase 3: nguồn mẫu là chân GPIO_1 đã đồng bộ.
    sync_2ff u_gpio_sync (
        .clk      (MAX10_CLK1_50),
        .rst_n    (KEY0),
        .async_in (GPIO_1),
        .sync_out (gpio_sync)
    );

    assign sample_data = gpio_sync;

    capture_core u_capture_core (
        .clk             (MAX10_CLK1_50),
        .rst_n           (KEY0),

        .arm_pulse       (arm_event),
        .trigger_pulse   (trigger_event),
        .sample_tick(tick_sample),
        .sample_data     (sample_data),

        .rd_addr         (read_addr),
        .rd_data         (read_data),

        .state           (capture_state),
        .armed           (capture_armed),
        .capturing       (capture_capturing),
        .done            (capture_done),

        .sample_we       (sample_we),
        .write_addr      (write_addr),
        .samples_written (samples_written)
    );
	 
	 sync_2ff u_trig_src_sync (
		 .clk(MAX10_CLK1_50), .rst_n(KEY0),
		 .async_in(SW4), .sync_out(trig_src_sync)
	);

	edge_detect u_gpio_edge (
		 .clk       (MAX10_CLK1_50),
		 .rst_n     (KEY0),
		 .level_in  (gpio_sync),
		 .pulse_out (gpio_rise_pulse)
	);

	assign trigger_pulse_sel = trig_src_sync ? gpio_rise_pulse : trigger_rise_pulse;

    // Đếm trên đúng mẫu được ghi vào RAM.
    ones_counter u_ones_counter (
        .clk               (MAX10_CLK1_50),
        .rst_n             (KEY0),
        .clear             (arm_event),
        .sample_valid      (sample_we),
        .sample_data       (sample_data),
        .ones_count        (ones_count),
        .transitions_count (transitions_count)
    );
	 
	 sync_2ff u_rate0_sync (
			 .clk(MAX10_CLK1_50), .rst_n(KEY0),
			 .async_in(SW2), .sync_out(rate_sel_sync[0])
		);
		sync_2ff u_rate1_sync (
			 .clk(MAX10_CLK1_50), .rst_n(KEY0),
			 .async_in(SW3), .sync_out(rate_sel_sync[1])
		);

		sample_tick_gen #(.CLK_HZ(50_000_000)) u_sample_tick (
			 .clk(MAX10_CLK1_50), .rst_n(KEY0),
			 .rate_sel(rate_sel_sync), .tick(tick_sample)
		);

    always_ff @(posedge MAX10_CLK1_50 or negedge KEY0) begin
        if (!KEY0)
            read_addr <= 8'd0;
        else if (capture_done && press_pulse)
            read_addr <= read_addr + 8'd1;
    end

    always_ff @(posedge MAX10_CLK1_50 or negedge KEY0) begin
        if (!KEY0)
            press_count <= 8'd0;
        else if (press_pulse)
            press_count <= press_count + 8'd1;
    end

    always_ff @(posedge MAX10_CLK1_50 or negedge KEY0) begin
        if (!KEY0)
            count <= '0;
        else
            count <= count + 1'b1;
    end

    assign LEDR0 = count[25];

    // SW0=1 sau DONE: xem thống kê. SW1=0: số bit 1, SW1=1: số lần đổi mức.
    assign stats_value = SW1 ? transitions_count : ones_count[7:0];

    always_comb begin
        if (capture_done && SW0) begin
            hex0_value = stats_value[7:4];
            hex1_value = stats_value[3:0];
            LEDR1      = SW1 ? 1'b0 : ones_count[8];
        end else if (capture_done) begin
            hex0_value = read_addr[7:4];
            hex1_value = read_addr[3:0];
            LEDR1      = read_data;
        end else begin
            hex0_value = {2'b00, capture_state};
            hex1_value = press_count[3:0];
            LEDR1      = key1_pressed_clean;
        end
    end

    hex_to_7seg u_hex0 (
        .hex (hex0_value),
        .seg (HEX0)
    );

    hex_to_7seg u_hex1 (
        .hex (hex1_value),
        .seg (HEX1)
    );

endmodule