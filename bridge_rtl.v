`timescale 1ns/1ps

module bridge_rtl(
    input hclk, hresetn, hselapb, hwrite,
    input [1:0] htrans,
    input [31:0] haddr, hwdata, prdata,
    output [31:0] paddr,
    output reg [31:0] pwdata,
    output psel, penable, pwrite, hresp, hready,
    output [31:0] hrdata
);

    localparam idle = 0, wwait = 1, write = 2, wenable = 3,
               read = 4, renable = 5;

    reg [2:0] present_state, next_state;
    reg [31:0] haddr_temp;
    wire valid = hselapb && htrans[1];

    assign paddr = haddr_temp;
    assign pwrite = present_state == write || present_state == wenable;
    assign penable = present_state == wenable || present_state == renable;
    assign psel = pwrite || present_state == read || present_state == renable;
    assign hready = present_state == idle || penable;
    assign hrdata = prdata;
    assign hresp = 1'b0;

    always @(*) begin
        case (present_state)
            idle, wenable, renable:
                if (valid)
                    next_state = hwrite ? wwait : read;
                else
                    next_state = idle;
            wwait: next_state = write;
            write: next_state = wenable;
            read:  next_state = renable;
            default: next_state = idle;
        endcase
    end

    always @(posedge hclk or negedge hresetn) begin
        if (!hresetn) begin
            present_state <= idle;
            haddr_temp <= 0;
            pwdata <= 0;
        end
        else begin
            present_state <= next_state;
            if (valid && hready)
                haddr_temp <= haddr;
            if (present_state == wwait)
                pwdata <= hwdata;
        end
    end
endmodule
