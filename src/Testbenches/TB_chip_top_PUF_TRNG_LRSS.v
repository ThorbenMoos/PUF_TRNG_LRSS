`timescale 1ns / 1ps

module TB_chip_top_PUF_TRNG_LRSS;

reg clk, rst, read, write;
reg [2:0] address;
reg [15:0] data_in;

wire clk_PAD, rst_PAD, read_PAD, write_PAD, trigger, analog_PAD;
wire [2:0] address_PAD;
wire [15:0] data_in_PAD;
wire [30:0] data_out;

parameter clk_period = 20;

// Unit Under Test
chip_top UUT (.clk_PAD(clk_PAD), .rst_PAD(rst_PAD), .read_PAD(read_PAD), .write_PAD(write_PAD), .address_PAD(address_PAD), .data_in_PAD(data_in_PAD), .data_out_PAD(data_out), .trigger_PAD(trigger), .analog_PAD(analog_PAD));

assign clk_PAD = clk;
assign #3 rst_PAD = rst;
assign #3 read_PAD = read;
assign #3 write_PAD = write;
assign #3 address_PAD = address;
assign #3 data_in_PAD = data_in;

`include "TB_PUF_TRNG_LRSS_body.vh"

endmodule
