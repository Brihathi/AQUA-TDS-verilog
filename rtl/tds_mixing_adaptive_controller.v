rtl/tds_mixing_adaptive_controller.v
*tds_mixing_adaptive_controller.v*



`timescale 1ns/1ps

module tds_mixing_adaptive_controller #(
    parameter integer SETTLE_CYCLES = 4,
    parameter integer STEP_HIGH_CYCLES = 2,
    parameter integer MAX_STEPS = 200,
    parameter integer FLOW_STEP = 1
)(
    input wire clk,
    input wire rst_n,
    input wire start,

    input wire [15:0] target_ppm,
    input wire [15:0] tolerance_ppm,

    input wire [15:0] ro_tds_ppm,
    input wire [15:0] bypass_tds_ppm,

    input wire [15:0] ro_flow_ml_min,
    input wire [15:0] initial_bypass_flow_ml_min,

    output reg [15:0] bypass_flow_ml_min,
    output reg [15:0] adjusted_ppm,

    output reg valve_step,
    output reg valve_dir,
    output reg busy,
    output reg done,
    output reg fault,
    output reg [2:0] state_debug,
    output reg [15:0] steps_taken
);

    localparam [2:0]
        IDLE      = 3'd0,
        SETTLE    = 3'd1,
        CHECK     = 3'd2,
        STEP_HIGH = 3'd3,
        STEP_LOW  = 3'd4,
        DONE      = 3'd5,
        FAULT     = 3'd6;

    reg [2:0] state;

    reg [31:0] timer_count;
    reg [15:0] burst_remaining;
    reg [2:0] selected_burst;

    reg [32:0] numerator;
    reg [16:0] denominator;

    wire [15:0] calculated_ppm =
                  (denominator != 0) ? (numerator / denominator) : 16'd0;
              wire [15:0] error_ppm =
    (calculated_ppm >= target_ppm) ?
    (calculated_ppm - target_ppm) :
    (target_ppm - calculated_ppm);

    always @(*) begin
        if (error_ppm > 40)
            selected_burst = 5;
        else if (error_ppm > 15)
            selected_burst = 3;
        else
            selected_burst = 1;
    end

    always @(*) begin
        state_debug = state;
    end

    always @(*) begin
        numerator =
              ({1'b0, ro_flow_ml_min} * ro_tds_ppm) +
    ({1'b0, bypass_flow_ml_min} * bypass_tds_ppm);

          denominator = {1'b0, ro_flow_ml_min} +
              {1'b0, bypass_flow_ml_min};
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE;
            timer_count <= 0;
            burst_remaining <= 0;
            steps_taken <= 0;

            bypass_flow_ml_min <= 0;
            adjusted_ppm <= 0;

            valve_step <= 0;
            valve_dir <= 0;
            busy <= 0;
            done <= 0;
            fault <= 0;
        end
        else begin
            valve_step <= 0;

            case (state)

                IDLE: begin
                    busy <= 0;
                    done <= 0;
                    fault <= 0;

                    timer_count <= 0;
                    steps_taken <= 0;

                    if (start) begin
                        bypass_flow_ml_min <=
                            initial_bypass_flow_ml_min;
                        busy <= 1;
                        state <= SETTLE;
                    end
                end

                SETTLE: begin
                    if (timer_count >= SETTLE_CYCLES-1) begin
                        timer_count <= 0;
                        state <= CHECK;
                    end
                    else
                        timer_count <= timer_count + 1;
                end

                CHECK: begin
                    if (ro_flow_ml_min == 0 ||
                        denominator == 0 ||
                        bypass_tds_ppm <= ro_tds_ppm ||
                        target_ppm <= ro_tds_ppm ||
                        target_ppm >= bypass_tds_ppm) begin
                        fault <= 1;
                        busy <= 0;
                        state <= FAULT;
                    end
                    else begin
                       adjusted_ppm <= calculated_ppm;

                        if (error_ppm <= tolerance_ppm) begin
                            done <= 1;
                            busy <= 0;
                            state <= DONE;
                        end
                        else if (steps_taken >= MAX_STEPS) begin
                            fault <= 1;
                            busy <= 0;
                            state <= FAULT;
                        end
                        else begin
                            valve_dir <= calculated_ppm < target_ppm;

                            if ((MAX_STEPS - steps_taken) <
                                selected_burst)
                                burst_remaining <=
                                    MAX_STEPS - steps_taken;
                            else
                                burst_remaining <= selected_burst;

                            timer_count <= 0;
                            state <= STEP_HIGH;
                        end
                    end
                end

                STEP_HIGH: begin
                    valve_step <= 1;

                    if (timer_count >= STEP_HIGH_CYCLES-1) begin
                        timer_count <= 0;
                        state <= STEP_LOW;
                    end
                    else
                        timer_count <= timer_count + 1;
                end

                STEP_LOW: begin
                    steps_taken <= steps_taken + 1;

                    if (valve_dir)
                        bypass_flow_ml_min <=
                            bypass_flow_ml_min + FLOW_STEP;
                    else if (bypass_flow_ml_min >= FLOW_STEP)
                        bypass_flow_ml_min <=
                            bypass_flow_ml_min - FLOW_STEP;

                    timer_count <= 0;

                    if (burst_remaining <= 1) begin
                        burst_remaining <= 0;
                        state <= SETTLE;
                    end
                    else begin
                        burst_remaining <= burst_remaining - 1;
                        state <= STEP_HIGH;
                    end
                end

                DONE: begin
                    busy <= 0;
                    if (!start)
                        state <= IDLE;
                end

                FAULT: begin
                    busy <= 0;
                    if (!start)
                        state <= IDLE;
                end

                default: begin
                    fault <= 1;
                    busy <= 0;
                    state <= FAULT;
                end
            endcase
        end
    end
endmodule
