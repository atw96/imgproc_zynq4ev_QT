`timescale 1ns/1ps

module tb_osd_blend;
    reg clk = 0;
    reg rstn = 0;
    always #3.333 clk = ~clk; // 150 MHz

    reg  [7:0]  awaddr;  reg awvalid; wire awready;
    reg  [31:0] wdata;   reg wvalid;  wire wready;
    wire [1:0]  bresp;   wire bvalid; reg bready;
    reg  [7:0]  araddr;  reg arvalid; wire arready;
    wire [31:0] rdata;   wire [1:0] rresp; wire rvalid; reg rready;

    reg  [23:0] v_tdata; reg v_tvalid; wire v_tready; reg v_tlast; reg [0:0] v_tuser;
    wire [23:0] m_tdata; wire m_tvalid; reg m_tready; wire m_tlast; wire [0:0] m_tuser;
    reg  [31:0] o_tdata; reg [3:0] o_tkeep; reg o_tvalid; wire o_tready; reg o_tlast; reg [0:0] o_tuser;

    osd_blend dut (
        .s_axi_aclk(clk), .s_axi_aresetn(rstn),
        .s_axi_awaddr(awaddr), .s_axi_awvalid(awvalid), .s_axi_awready(awready),
        .s_axi_wdata(wdata), .s_axi_wstrb(4'hF), .s_axi_wvalid(wvalid), .s_axi_wready(wready),
        .s_axi_bresp(bresp), .s_axi_bvalid(bvalid), .s_axi_bready(bready),
        .s_axi_araddr(araddr), .s_axi_arvalid(arvalid), .s_axi_arready(arready),
        .s_axi_rdata(rdata), .s_axi_rresp(rresp), .s_axi_rvalid(rvalid), .s_axi_rready(rready),
        .s_axis_vid_tdata(v_tdata), .s_axis_vid_tvalid(v_tvalid), .s_axis_vid_tready(v_tready),
        .s_axis_vid_tlast(v_tlast), .s_axis_vid_tuser(v_tuser),
        .m_axis_vid_tdata(m_tdata), .m_axis_vid_tvalid(m_tvalid), .m_axis_vid_tready(m_tready),
        .m_axis_vid_tlast(m_tlast), .m_axis_vid_tuser(m_tuser),
        .s_axis_osd_tdata(o_tdata), .s_axis_osd_tkeep(o_tkeep), .s_axis_osd_tvalid(o_tvalid),
        .s_axis_osd_tready(o_tready), .s_axis_osd_tlast(o_tlast), .s_axis_osd_tuser(o_tuser)
    );

    integer errors;
    integer i, x, y;
    localparam W = 8;
    localparam H = 4;

    task axi_write;
        input [7:0] addr;
        input [31:0] data;
        begin
            @(posedge clk);
            awaddr <= addr; awvalid <= 1; wdata <= data; wvalid <= 1; bready <= 1;
            wait (awready && wready);
            @(posedge clk);
            awvalid <= 0; wvalid <= 0;
            wait (bvalid);
            @(posedge clk);
            bready <= 0;
        end
    endtask

    task axi_read;
        input [7:0] addr;
        output [31:0] data;
        begin
            @(posedge clk);
            araddr <= addr; arvalid <= 1; rready <= 1;
            wait (arready);
            @(posedge clk);
            arvalid <= 0;
            wait (rvalid);
            data = rdata;
            @(posedge clk);
            rready <= 0;
        end
    endtask

    function [7:0] blend_ref;
        input [7:0] osd_p;
        input [7:0] vid;
        input [7:0] a;
        integer prod, quot, sum;
        begin
            prod = vid * (255 - a);
            quot = (prod + 1 + (prod >> 8)) >> 8;
            sum = osd_p + quot;
            blend_ref = (sum > 255) ? 8'hFF : sum[7:0];
        end
    endfunction

    task drive_frame;
        input integer with_osd;
        input [7:0] alpha;
        input integer starve_after;
        input integer bad_eol;
        input integer miss_sof;
        input integer bp_rand;
        integer xx, yy, starve;
        reg [7:0] vr, vg, vb, er, eg, eb;
        begin
            starve = 0;
            for (yy = 0; yy < H; yy = yy + 1) begin
                for (xx = 0; xx < W; xx = xx + 1) begin
                    vr = xx[7:0] * 8;
                    vg = yy[7:0] * 16;
                    vb = 8'h40;
                    v_tdata  <= {vr, vg, vb};
                    v_tvalid <= 1;
                    v_tlast  <= (xx == W-1) && !(bad_eol && yy == 1);
                    v_tuser  <= (xx == 0 && yy == 0) ? 1'b1 : 1'b0;
                    if (with_osd && !(starve_after >= 0 && starve >= starve_after)) begin
                        o_tdata  <= {alpha, 8'h80, 8'h40, 8'h20};
                        o_tkeep  <= 4'hF;
                        o_tvalid <= 1;
                        o_tlast  <= (xx == W-1);
                        o_tuser  <= (xx == 0 && yy == 0 && !miss_sof) ? 1'b1 : 1'b0;
                    end else begin
                        o_tvalid <= 0;
                        o_tuser  <= 0;
                        o_tlast  <= 0;
                    end
                    m_tready <= bp_rand ? (($random & 3) != 0) : 1'b1;
                    @(posedge clk);
                    while (!(v_tvalid && v_tready)) begin
                        m_tready <= bp_rand ? (($random & 3) != 0) : 1'b1;
                        @(posedge clk);
                    end
                    if (m_tvalid && m_tready) begin
                        if (with_osd && dut.enable_act && dut.synced && !dut.drop_osd && o_tvalid &&
                            !(starve_after >= 0 && starve >= starve_after) && !miss_sof) begin
                            er = blend_ref(8'h80, vr, alpha);
                            eg = blend_ref(8'h40, vg, alpha);
                            eb = blend_ref(8'h20, vb, alpha);
                            if (m_tdata !== {er, eg, eb}) begin
                                $display("BLEND mismatch y=%0d x=%0d got=%h exp=%h a=%0d", yy, xx, m_tdata, {er,eg,eb}, alpha);
                                errors = errors + 1;
                            end
                        end else if (!with_osd || miss_sof || (starve_after >= 0 && starve >= starve_after && dut.drop_osd)) begin
                            if (m_tdata !== {vr, vg, vb} && !dut.enable_act) begin
                                $display("PASSTHRU mismatch y=%0d x=%0d got=%h", yy, xx, m_tdata);
                                errors = errors + 1;
                            end
                        end
                    end
                    starve = starve + 1;
                    v_tvalid <= 0;
                    o_tvalid <= 0;
                    m_tready <= 1;
                    @(posedge clk);
                end
            end
            v_tvalid <= 0;
            o_tvalid <= 0;
            m_tready <= 1;
        end
    endtask

    reg [31:0] rd;
    initial begin
        errors = 0;
        awvalid = 0; wvalid = 0; bready = 0; arvalid = 0; rready = 0;
        v_tvalid = 0; o_tvalid = 0; m_tready = 1; o_tkeep = 4'hF;
        v_tuser = 0; o_tuser = 0; v_tlast = 0; o_tlast = 0;
        repeat (8) @(posedge clk);
        rstn = 1;
        repeat (4) @(posedge clk);

        axi_read(8'h08, rd);
        if (rd !== 32'h4F534431) begin
            $display("ID mismatch %h", rd);
            errors = errors + 1;
        end
        axi_read(8'h00, rd);
        if (rd[0] !== 1'b0) begin
            $display("reset enable not 0");
            errors = errors + 1;
        end

        $display("CASE passthrough default");
        drive_frame(0, 0, -1, 0, 0, 0);

        axi_write(8'h00, 32'h1);
        $display("CASE alpha 0");
        drive_frame(1, 8'd0, -1, 0, 0, 0);
        $display("CASE alpha 128");
        drive_frame(1, 8'd128, -1, 0, 0, 0);
        $display("CASE alpha 255");
        drive_frame(1, 8'd255, -1, 0, 0, 0);
        $display("CASE random backpressure");
        drive_frame(1, 8'd128, -1, 0, 0, 1);
        $display("CASE OSD underrun");
        drive_frame(1, 8'd128, 5, 0, 0, 0);
        $display("CASE missing SOF");
        drive_frame(1, 8'd128, -1, 0, 1, 0);
        $display("CASE OSD SOF held until video SOF");
        // Present OSD SOF several cycles before the video frame. Blend must
        // hold that beat and still composite once video SOF arrives.
        o_tdata  <= {8'd128, 8'h80, 8'h40, 8'h20};
        o_tkeep  <= 4'hF;
        o_tvalid <= 1;
        o_tlast  <= 0;
        o_tuser  <= 1;
        v_tvalid <= 0;
        repeat (6) @(posedge clk);
        if (o_tready !== 1'b0) begin
            $display("OSD SOF was not held before video SOF");
            errors = errors + 1;
        end
        drive_frame(1, 8'd128, -1, 0, 0, 0);
        $display("CASE bad line length");
        drive_frame(1, 8'd128, -1, 1, 0, 0);
        $display("CASE disable mid-run");
        axi_write(8'h00, 32'h0);
        drive_frame(1, 8'd255, -1, 0, 0, 0);
        axi_read(8'h00, rd);
        if (rd[0] !== 1'b0) begin
            $display("disable did not take effect");
            errors = errors + 1;
        end

        axi_read(8'h04, rd);
        $display("underrun_cnt=%0d", rd);

        if (errors == 0) begin
            $display("TB_OSD_BLEND PASS");
        end else begin
            $display("TB_OSD_BLEND FAIL errors=%0d", errors);
        end
        $finish;
    end
endmodule
