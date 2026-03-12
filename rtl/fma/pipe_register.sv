module pipe_register #(
    parameter DATAW = 32
) (
    input  logic             clk,
    input  logic             rst_n,
    input  logic             valid_in,
    output logic             ready_in,
    input  logic [DATAW-1:0] data_in,
    output logic             valid_out,
    input  logic             ready_out,
    output logic [DATAW-1:0] data_out
);

    // back pressure
    assign ready_in = (ready_out || ~valid_out);

    // pipeline
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            {valid_out, data_out} <= {DATAW+1{1'b0}};
        end else if (ready_in) begin
            {valid_out, data_out} <= {valid_in, data_in};
        end
    end

endmodule
