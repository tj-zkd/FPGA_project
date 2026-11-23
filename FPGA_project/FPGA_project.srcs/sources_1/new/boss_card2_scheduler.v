`timescale 1ns / 1ps

// Easy branch of BossCard2. The two ordinary launches are 200 frames apart.
// The two-projectile launch follows 260 frames later; the next cycle starts
// 230 frames after that. Emit signals are single-clock pulses.
module boss_card2_scheduler (
    input wire clk,
    input wire reset_n,
    input wire enable,
    input wire frame_pulse,
    output reg emit_aimed,
    output reg emit_cross
);
    localparam [1:0] FIRST_AIM = 2'd0, SECOND_AIM = 2'd1, CROSS = 2'd2;
    reg [1:0] state;
    reg [8:0] remaining;

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            state <= FIRST_AIM;
            remaining <= 9'd93;
            emit_aimed <= 1'b0;
            emit_cross <= 1'b0;
        end else begin
            emit_aimed <= 1'b0;
            emit_cross <= 1'b0;
            if (!enable) begin
                state <= FIRST_AIM;
                remaining <= 9'd93;
            end else if (frame_pulse) begin
                if (remaining != 0) begin
                    remaining <= remaining - 1'b1;
                end else begin
                    case (state)
                        FIRST_AIM: begin
                            emit_aimed <= 1'b1;
                            state <= SECOND_AIM;
                            remaining <= 9'd199;
                        end
                        SECOND_AIM: begin
                            emit_aimed <= 1'b1;
                            state <= CROSS;
                            remaining <= 9'd259;
                        end
                        CROSS: begin
                            emit_cross <= 1'b1;
                            state <= FIRST_AIM;
                            remaining <= 9'd229;
                        end
                        default: begin
                            state <= FIRST_AIM;
                            remaining <= 9'd93;
                        end
                    endcase
                end
            end
        end
    end
endmodule
