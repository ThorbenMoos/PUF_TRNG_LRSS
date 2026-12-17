`timescale 1ns / 1ps

module TB_PUF_TRNG_LRSS_verilog;

reg clk, rst, read, write;
reg [2:0] address;
reg [15:0] data_in;
wire [30:0] data_out;
wire trigger;

parameter clk_period = 20;

// Unit Under Test
PUF_TRNG_LRSS UUT (.clk(clk), .rst(rst), .read(read), .write(write), .address(address), .data_in(data_in), .data_out(data_out), .trigger(trigger));

`include "TB_PUF_TRNG_LRSS_body.vh"

endmodule
