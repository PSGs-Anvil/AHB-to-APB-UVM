`timescale 1ns/1ps
interface bridge_if(input bit hclk);
    bit hresetn, hselapb, hwrite;
    bit [1:0] htrans;
    bit [31:0] haddr, hwdata;
    wire [31:0] hrdata, prdata, paddr, pwdata;
    wire hready, hresp, psel, penable, pwrite;
endinterface

`include "bridge_pkg.sv"

module top;
    import uvm_pkg::*;
    import bridge_pkg::*;
    bit clk;
    bridge_if bus(clk);
    bit [31:0] ram[0:63];

    always #5 clk = !clk;
    bridge_rtl dut(
        .hclk(clk), .hresetn(bus.hresetn), .hselapb(bus.hselapb),
        .htrans(bus.htrans), .hwrite(bus.hwrite), .haddr(bus.haddr),
        .hwdata(bus.hwdata), .hrdata(bus.hrdata), .hready(bus.hready),
        .hresp(bus.hresp), .psel(bus.psel), .penable(bus.penable),
        .paddr(bus.paddr), .pwrite(bus.pwrite), .pwdata(bus.pwdata),
        .prdata(bus.prdata)
    );

    assign bus.prdata = ram[bus.paddr[7:2]];
    always @(posedge clk)
        if (bus.psel && bus.penable && bus.pwrite)
            ram[bus.paddr[7:2]] <= bus.pwdata;

    initial begin
        repeat (4) @(negedge clk);
        bus.hresetn = 1;
    end
    initial begin
        uvm_config_db#(virtual bridge_if)::set(null, "*", "vif", bus);
        run_test("bridge_test");
    end
    initial #100000 $fatal(1, "Bridge timeout");
endmodule
