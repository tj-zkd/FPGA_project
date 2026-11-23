`timescale 1ns / 1ps

// One curve head and a 64-point history. Position is Q14.6, speed and angle
// are Q13, and the shared angle lookup returns cosine and sine in Q14.
// A lookup takes two clocks after a frame pulse; frame pulses must be spaced
// far enough apart for busy to return low. read_offset=0 reads the newest point.
module curve_laser_motion (
    input wire clk,
    input wire reset_n,
    input wire clear,
    input wire start,
    input wire frame_pulse,
    input wire signed [19:0] start_x, start_y,
    input wire signed [15:0] start_angle,
    input wire signed [17:0] start_speed,
    input wire [15:0] start_0, duration_0, start_1, duration_1,
    input wire signed [17:0] acceleration_0, acceleration_1,
    input wire signed [15:0] turn_rate_0, turn_rate_1,
    output wire signed [15:0] lookup_angle,
    input wire signed [15:0] lookup_cos, lookup_sin,
    input wire [5:0] read_offset,
    output wire read_valid,
    output wire signed [19:0] read_x, read_y,
    output reg active,
    output wire busy,
    output reg [6:0] point_count
);
    localparam [1:0] IDLE=0, WAIT_LOOKUP=1, UPDATE=2;
    localparam signed [17:0] PI=18'sd25736, TWO_PI=18'sd51472;
    reg [1:0] state;
    reg signed [19:0] head_x, head_y;
    reg signed [15:0] angle;
    reg signed [17:0] speed;
    reg [15:0] age;
    reg [15:0] r_start_0, r_duration_0, r_start_1, r_duration_1;
    reg signed [17:0] r_acceleration_0, r_acceleration_1;
    reg signed [15:0] r_turn_0, r_turn_1;
    reg [5:0] head_index;
    reg signed [19:0] history_x [0:63];
    reg signed [19:0] history_y [0:63];
    wire [5:0] read_index = head_index - read_offset;
    wire stage_0 = age >= r_start_0 && {1'b0,age} < ({1'b0,r_start_0}+{1'b0,r_duration_0});
    wire stage_1 = age >= r_start_1 && {1'b0,age} < ({1'b0,r_start_1}+{1'b0,r_duration_1});
    wire signed [15:0] turn = stage_0 ? r_turn_0 : stage_1 ? r_turn_1 : 16'sd0;
    wire signed [17:0] acceleration = stage_0 ? r_acceleration_0 : stage_1 ? r_acceleration_1 : 18'sd0;
    wire signed [18:0] angle_sum = $signed(angle) + $signed(turn);
    wire signed [18:0] angle_wrapped = angle_sum > PI ? angle_sum - TWO_PI :
                                        angle_sum < -PI ? angle_sum + TWO_PI : angle_sum;
    wire signed [18:0] speed_sum = $signed(speed) + $signed(acceleration);
    wire signed [33:0] delta_x = $signed(lookup_cos) * $signed(speed);
    wire signed [33:0] delta_y = $signed(lookup_sin) * $signed(speed);
    wire signed [19:0] next_x = head_x + (delta_x >>> 21);
    wire signed [19:0] next_y = head_y + (delta_y >>> 21);
    assign lookup_angle = angle;
    assign busy = state != IDLE;
    assign read_valid = active && {1'b0,read_offset} < point_count;
    assign read_x = history_x[read_index];
    assign read_y = history_y[read_index];

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            active <= 0; state <= IDLE; point_count <= 0; head_index <= 0;
            head_x <= 0; head_y <= 0; angle <= 0; speed <= 0; age <= 0;
            r_start_0 <= 0; r_duration_0 <= 0; r_start_1 <= 0; r_duration_1 <= 0;
            r_acceleration_0 <= 0; r_acceleration_1 <= 0; r_turn_0 <= 0; r_turn_1 <= 0;
        end else if (clear) begin
            active <= 0; state <= IDLE; point_count <= 0;
        end else if (start) begin
            active <= 1; state <= IDLE; point_count <= 1; head_index <= 0;
            head_x <= start_x; head_y <= start_y; angle <= start_angle; speed <= start_speed; age <= 0;
            r_start_0 <= start_0; r_duration_0 <= duration_0;
            r_start_1 <= start_1; r_duration_1 <= duration_1;
            r_acceleration_0 <= acceleration_0; r_acceleration_1 <= acceleration_1;
            r_turn_0 <= turn_rate_0; r_turn_1 <= turn_rate_1;
            history_x[0] <= start_x; history_y[0] <= start_y;
        end else begin
            case (state)
                IDLE: if (frame_pulse && active) state <= WAIT_LOOKUP;
                WAIT_LOOKUP: state <= UPDATE;
                UPDATE: begin
                    head_x <= next_x; head_y <= next_y;
                    head_index <= head_index + 1'b1;
                    history_x[head_index + 6'd1] <= next_x;
                    history_y[head_index + 6'd1] <= next_y;
                    if (point_count < 64) point_count <= point_count + 1'b1;
                    angle <= angle_wrapped[15:0];
                    if (speed_sum < 0) speed <= 0;
                    else if (speed_sum > 19'sd131071) speed <= 18'sd131071;
                    else speed <= speed_sum[17:0];
                    if (age != 16'hffff) age <= age + 1'b1;
                    state <= IDLE;
                end
                default: state <= IDLE;
            endcase
        end
    end
endmodule
