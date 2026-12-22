*Test bench code*
`timescale 1ns/1ps

module tds_mixing_adaptive_tb;

    reg clk = 0;
    always #5 clk = ~clk;

    reg rst_n = 0;
    reg start = 0;

    reg [15:0] target_ppm;
    reg [15:0] bypass_tds_ppm;
    reg [15:0] ro_tds_ppm;

    localparam integer RO_FLOW = 200;
    localparam integer INITIAL_BYPASS_FLOW = 50;
    localparam integer TOLERANCE = 5;

    wire [15:0] bypass_flow_ml_min;
    wire [15:0] adjusted_ppm;

    wire valve_step, valve_dir;
    wire busy, done, fault;
    wire [2:0] state_debug;
    wire [15:0] steps_taken;

    integer initial_mix_ppm;

    tds_mixing_adaptive_controller #(
        .SETTLE_CYCLES(2),
        .STEP_HIGH_CYCLES(1),
        .MAX_STEPS(200),
        .FLOW_STEP(1)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .start(start),

        .target_ppm(target_ppm),
        .tolerance_ppm(TOLERANCE),

        .ro_tds_ppm(ro_tds_ppm),
        .bypass_tds_ppm(bypass_tds_ppm),

        .ro_flow_ml_min(RO_FLOW),
        .initial_bypass_flow_ml_min(INITIAL_BYPASS_FLOW),

        .bypass_flow_ml_min(bypass_flow_ml_min),
        .adjusted_ppm(adjusted_ppm),

        .valve_step(valve_step),
        .valve_dir(valve_dir),
        .busy(busy),
        .done(done),
        .fault(fault),
        .state_debug(state_debug),
        .steps_taken(steps_taken)
    );

    initial begin

        $display("");
        $display("========================================");
        $display("       AQUA-TDS ADAPTIVE CONTROLLER");
        $display("========================================");

        $display("Enter Target TDS (ppm):");
        $fscanf(32'h80000000, "%d", target_ppm);

        $display("Enter High-TDS Bypass Water TDS (ppm):");
        $fscanf(32'h80000000, "%d", bypass_tds_ppm);

        $display("Enter Purified RO Water TDS (ppm):");
        $fscanf(32'h80000000, "%d", ro_tds_ppm);

        if (ro_tds_ppm >= bypass_tds_ppm ||
            target_ppm <= ro_tds_ppm ||
            target_ppm >= bypass_tds_ppm) begin

            $display("INVALID INPUT: Target must be between");
            $display("RO TDS and bypass water TDS.");
            $finish;
        end

        initial_mix_ppm =
            ((RO_FLOW * ro_tds_ppm) +
            (INITIAL_BYPASS_FLOW * bypass_tds_ppm)) /
            (RO_FLOW + INITIAL_BYPASS_FLOW);

        $display("");
        $display("========== INPUT PARAMETERS ==========");
        $display("Target TDS          : %0d ppm", target_ppm);
        $display("High-TDS Water      : %0d ppm", bypass_tds_ppm);
        $display("Purified RO Water   : %0d ppm", ro_tds_ppm);
        $display("RO Flow             : %0d mL/min", RO_FLOW);
        $display("Initial Bypass Flow : %0d mL/min",
                 INITIAL_BYPASS_FLOW);
        $display("Tolerance           : +/- %0d ppm", TOLERANCE);

        $display("");
        $display("========== MIXING EQUATION ==========");
        $display("Adjusted TDS = (Qro*TDSro + Qb*TDSb)");
        $display("               / (Qro + Qb)");

        $display("");
        $display("Initial calculation:");
        $display("TDS = ((%0d*%0d) + (%0d*%0d)) / (%0d+%0d)",
                 RO_FLOW, ro_tds_ppm,
                 INITIAL_BYPASS_FLOW, bypass_tds_ppm,
                 RO_FLOW, INITIAL_BYPASS_FLOW);

        $display("Initial Mixed TDS : %0d ppm", initial_mix_ppm);

        $dumpfile("tds_mixing_adaptive.vcd");
        $dumpvars(0, tds_mixing_adaptive_tb);

        #20;
        rst_n = 1;

        #10;
        start = 1;

        #10;
        start = 0;

        wait(done || fault);

        $display("");
        $display("========== FINAL RESULTS ==========");
        $display("Target TDS          : %0d ppm", target_ppm);
        $display("Final Bypass Flow   : %0d mL/min",
                 bypass_flow_ml_min);
        $display("Final Adjusted TDS  : %0d ppm", adjusted_ppm);

        $display("Difference from Target: %0d ppm",
                 (adjusted_ppm >= target_ppm) ?
                 (adjusted_ppm-target_ppm) :
                 (target_ppm-adjusted_ppm));

        $display("Valve Steps         : %0d", steps_taken);

        if (done)
            $display("Controller Status   : TARGET ACHIEVED");
        else
            $display("Controller Status   : FAULT");

        $display("========================================");

        #20;
        $finish;
    end

    initial begin
        #100000;
        $display("ERROR: Simulation timeout!");
        $finish;
    end

endmodule
