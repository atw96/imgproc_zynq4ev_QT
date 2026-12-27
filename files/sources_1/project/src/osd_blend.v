// osd_blend.v -- PL OSD alpha blend on the HDMI AXIS path (pl_clk0).
// Video: 24-bit {R,G,B}. OSD: 32-bit premultiplied 0xAARRGGBB.
// Never backpressures video because of OSD. Missing/late OSD => passthrough.
// Enable takes effect on the next video SOF. Reset default: blend off.
`timescale 1ns/1ps

module osd_blend #(
    parameter integer C_S_AXI_ADDR_WIDTH = 8,
    parameter integer C_S_AXI_DATA_WIDTH = 32
) (
    (* X_INTERFACE_INFO = "xilinx.com:signal:clock:1.0 s_axi_aclk CLK" *)
    (* X_INTERFACE_PARAMETER = "ASSOCIATED_BUSIF S_AXI:S_AXIS_VID:M_AXIS_VID:S_AXIS_OSD, ASSOCIATED_RESET s_axi_aresetn" *)
    input  wire                              s_axi_aclk,
    (* X_INTERFACE_INFO = "xilinx.com:signal:reset:1.0 s_axi_aresetn RST" *)
    (* X_INTERFACE_PARAMETER = "POLARITY ACTIVE_LOW" *)
    input  wire                              s_axi_aresetn,

    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 S_AXI AWADDR" *)
    input  wire [C_S_AXI_ADDR_WIDTH-1:0]     s_axi_awaddr,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 S_AXI AWVALID" *)
    input  wire                              s_axi_awvalid,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 S_AXI AWREADY" *)
    output reg                               s_axi_awready,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 S_AXI WDATA" *)
    input  wire [C_S_AXI_DATA_WIDTH-1:0]     s_axi_wdata,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 S_AXI WSTRB" *)
    input  wire [(C_S_AXI_DATA_WIDTH/8)-1:0] s_axi_wstrb,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 S_AXI WVALID" *)
    input  wire                              s_axi_wvalid,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 S_AXI WREADY" *)
    output reg                               s_axi_wready,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 S_AXI BRESP" *)
    output wire [1:0]                        s_axi_bresp,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 S_AXI BVALID" *)
    output reg                               s_axi_bvalid,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 S_AXI BREADY" *)
    input  wire                              s_axi_bready,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 S_AXI ARADDR" *)
    input  wire [C_S_AXI_ADDR_WIDTH-1:0]     s_axi_araddr,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 S_AXI ARVALID" *)
    input  wire                              s_axi_arvalid,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 S_AXI ARREADY" *)
    output reg                               s_axi_arready,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 S_AXI RDATA" *)
    output reg  [C_S_AXI_DATA_WIDTH-1:0]     s_axi_rdata,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 S_AXI RRESP" *)
    output wire [1:0]                        s_axi_rresp,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 S_AXI RVALID" *)
    output reg                               s_axi_rvalid,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 S_AXI RREADY" *)
    input  wire                              s_axi_rready,

    (* X_INTERFACE_INFO = "xilinx.com:interface:axis:1.0 S_AXIS_VID TDATA" *)
    input  wire [23:0]                       s_axis_vid_tdata,
    (* X_INTERFACE_INFO = "xilinx.com:interface:axis:1.0 S_AXIS_VID TVALID" *)
    input  wire                              s_axis_vid_tvalid,
    (* X_INTERFACE_INFO = "xilinx.com:interface:axis:1.0 S_AXIS_VID TREADY" *)
    output wire                              s_axis_vid_tready,
    (* X_INTERFACE_INFO = "xilinx.com:interface:axis:1.0 S_AXIS_VID TLAST" *)
    input  wire                              s_axis_vid_tlast,
    (* X_INTERFACE_INFO = "xilinx.com:interface:axis:1.0 S_AXIS_VID TUSER" *)
    (* X_INTERFACE_PARAMETER = "XIL_INTERFACENAME S_AXIS_VID, TDATA_NUM_BYTES 3, HAS_TLAST 1, HAS_TUSER 1, TUSER_WIDTH 1" *)
    input  wire [0:0]                        s_axis_vid_tuser,

    (* X_INTERFACE_INFO = "xilinx.com:interface:axis:1.0 M_AXIS_VID TDATA" *)
    output wire [23:0]                       m_axis_vid_tdata,
    (* X_INTERFACE_INFO = "xilinx.com:interface:axis:1.0 M_AXIS_VID TVALID" *)
    output wire                              m_axis_vid_tvalid,
    (* X_INTERFACE_INFO = "xilinx.com:interface:axis:1.0 M_AXIS_VID TREADY" *)
    input  wire                              m_axis_vid_tready,
    (* X_INTERFACE_INFO = "xilinx.com:interface:axis:1.0 M_AXIS_VID TLAST" *)
    output wire                              m_axis_vid_tlast,
    (* X_INTERFACE_INFO = "xilinx.com:interface:axis:1.0 M_AXIS_VID TUSER" *)
    (* X_INTERFACE_PARAMETER = "XIL_INTERFACENAME M_AXIS_VID, TDATA_NUM_BYTES 3, HAS_TLAST 1, HAS_TUSER 1, TUSER_WIDTH 1" *)
    output wire [0:0]                        m_axis_vid_tuser,

    (* X_INTERFACE_INFO = "xilinx.com:interface:axis:1.0 S_AXIS_OSD TDATA" *)
    input  wire [31:0]                       s_axis_osd_tdata,
    (* X_INTERFACE_INFO = "xilinx.com:interface:axis:1.0 S_AXIS_OSD TKEEP" *)
    input  wire [3:0]                        s_axis_osd_tkeep,
    (* X_INTERFACE_INFO = "xilinx.com:interface:axis:1.0 S_AXIS_OSD TVALID" *)
    input  wire                              s_axis_osd_tvalid,
    (* X_INTERFACE_INFO = "xilinx.com:interface:axis:1.0 S_AXIS_OSD TREADY" *)
    output wire                              s_axis_osd_tready,
    (* X_INTERFACE_INFO = "xilinx.com:interface:axis:1.0 S_AXIS_OSD TLAST" *)
    input  wire                              s_axis_osd_tlast,
    (* X_INTERFACE_INFO = "xilinx.com:interface:axis:1.0 S_AXIS_OSD TUSER" *)
    (* X_INTERFACE_PARAMETER = "XIL_INTERFACENAME S_AXIS_OSD, TDATA_NUM_BYTES 4, HAS_TKEEP 1, HAS_TLAST 1, HAS_TUSER 1, TUSER_WIDTH 1" *)
    input  wire [0:0]                        s_axis_osd_tuser
);

    localparam [31:0] ID_VALUE = 32'h4F534431; // "OSD1"

    assign s_axi_bresp = 2'b00;
    assign s_axi_rresp = 2'b00;

    reg        enable_req;
    reg        enable_act;
    reg [31:0] under_cnt;
    reg        synced;
    reg        drop_osd;

    wire fire_vid = s_axis_vid_tvalid & s_axis_vid_tready;
    wire sof      = fire_vid & s_axis_vid_tuser[0];
    wire eol      = fire_vid & s_axis_vid_tlast;

    // Video path is a pure handshake passthrough. OSD never stalls it.
    assign s_axis_vid_tready = m_axis_vid_tready;
    assign m_axis_vid_tvalid = s_axis_vid_tvalid;
    assign m_axis_vid_tlast  = s_axis_vid_tlast;
    assign m_axis_vid_tuser  = s_axis_vid_tuser;

    wire osd_have = s_axis_osd_tvalid;
    wire osd_sof  = s_axis_osd_tuser[0];
    // Hold the OSD SOF beat until the matching video SOF. Free-running MM2S
    // almost never presents SOF on the same cycle as video SOF, and draining
    // while unsynced would throw that SOF away.
    wire wait_sof  = enable_act & (drop_osd | ~synced);
    wire hold_sof  = wait_sof & osd_have & osd_sof;
    wire start_sync = wait_sof & sof & osd_have & osd_sof;
    wire osd_need = enable_act & ((synced & ~drop_osd) | start_sync);
    wire use_osd  = osd_need & osd_have & fire_vid;

    // Idle: drain. Waiting: drain until SOF, then hold that beat for video SOF.
    // Synced: consume one OSD pixel per accepted video pixel. Never stall video.
    assign s_axis_osd_tready = (~enable_act) ? 1'b1 :
                               wait_sof ? (hold_sof ? sof : 1'b1) :
                               (fire_vid ? 1'b1 : 1'b0);

    function [7:0] sat_add;
        input [8:0] v;
        begin
            sat_add = v[8] ? 8'hFF : v[7:0];
        end
    endfunction

    function [7:0] blend_ch;
        input [7:0] osd_p;
        input [7:0] vid;
        input [7:0] a;
        reg [15:0] prod;
        reg [15:0] quot;
        begin
            prod = vid * (8'd255 - a);
            // n/255 ~= (n + 1 + (n>>8)) >> 8 for n <= 255*255
            quot = (prod + 16'd1 + (prod >> 8)) >> 8;
            blend_ch = sat_add({1'b0, osd_p} + {1'b0, quot[7:0]});
        end
    endfunction

    wire [7:0] osd_a = s_axis_osd_tdata[31:24];
    wire [7:0] osd_r = s_axis_osd_tdata[23:16];
    wire [7:0] osd_g = s_axis_osd_tdata[15:8];
    wire [7:0] osd_b = s_axis_osd_tdata[7:0];
    wire [7:0] vid_r = s_axis_vid_tdata[23:16];
    wire [7:0] vid_g = s_axis_vid_tdata[15:8];
    wire [7:0] vid_b = s_axis_vid_tdata[7:0];

    wire [23:0] blended = {
        blend_ch(osd_r, vid_r, osd_a),
        blend_ch(osd_g, vid_g, osd_a),
        blend_ch(osd_b, vid_b, osd_a)
    };

    assign m_axis_vid_tdata = use_osd ? blended : s_axis_vid_tdata;

    // AXI-Lite
    reg        aw_hs, w_hs;
    reg [7:0]  awaddr_r;
    always @(posedge s_axi_aclk) begin
        if (!s_axi_aresetn) begin
            s_axi_awready <= 1'b0;
            s_axi_wready  <= 1'b0;
            s_axi_bvalid  <= 1'b0;
            aw_hs <= 1'b0;
            w_hs  <= 1'b0;
            awaddr_r <= 8'd0;
            enable_req <= 1'b0;
        end else begin
            s_axi_awready <= 1'b0;
            s_axi_wready  <= 1'b0;
            if (!aw_hs && s_axi_awvalid) begin
                s_axi_awready <= 1'b1;
                aw_hs <= 1'b1;
                awaddr_r <= s_axi_awaddr;
            end
            if (!w_hs && s_axi_wvalid) begin
                s_axi_wready <= 1'b1;
                w_hs <= 1'b1;
            end
            if (aw_hs && w_hs && !s_axi_bvalid) begin
                s_axi_bvalid <= 1'b1;
                aw_hs <= 1'b0;
                w_hs  <= 1'b0;
                if (awaddr_r[7:0] == 8'h00)
                    enable_req <= s_axi_wdata[0];
            end else if (s_axi_bvalid && s_axi_bready) begin
                s_axi_bvalid <= 1'b0;
            end
        end
    end

    always @(posedge s_axi_aclk) begin
        if (!s_axi_aresetn) begin
            s_axi_arready <= 1'b0;
            s_axi_rvalid  <= 1'b0;
            s_axi_rdata   <= 32'd0;
        end else begin
            s_axi_arready <= 1'b0;
            if (!s_axi_rvalid && s_axi_arvalid) begin
                s_axi_arready <= 1'b1;
                s_axi_rvalid  <= 1'b1;
                case (s_axi_araddr[7:0])
                    8'h00: s_axi_rdata <= {31'd0, enable_act};
                    8'h04: s_axi_rdata <= under_cnt;
                    8'h08: s_axi_rdata <= ID_VALUE;
                    default: s_axi_rdata <= 32'd0;
                endcase
            end else if (s_axi_rvalid && s_axi_rready) begin
                s_axi_rvalid <= 1'b0;
            end
        end
    end

    always @(posedge s_axi_aclk) begin
        if (!s_axi_aresetn) begin
            enable_act <= 1'b0;
            under_cnt  <= 32'd0;
            synced     <= 1'b0;
            drop_osd   <= 1'b1;
        end else begin
            if (sof)
                enable_act <= enable_req;

            if (!enable_act) begin
                synced   <= 1'b0;
                drop_osd <= 1'b1;
            end else if (sof) begin
                if (osd_have && osd_sof) begin
                    synced   <= 1'b1;
                    drop_osd <= 1'b0;
                end else begin
                    synced   <= 1'b0;
                    drop_osd <= 1'b1;
                    under_cnt <= under_cnt + 32'd1;
                end
            end else if (fire_vid && synced && !drop_osd) begin
                if (!osd_have) begin
                    drop_osd  <= 1'b1;
                    synced    <= 1'b0;
                    under_cnt <= under_cnt + 32'd1;
                end else if (eol && !s_axis_osd_tlast) begin
                    drop_osd  <= 1'b1;
                    synced    <= 1'b0;
                    under_cnt <= under_cnt + 32'd1;
                end
            end
        end
    end

    // tkeep unused except to keep the interface complete
    wire unused_keep = |s_axis_osd_tkeep;

endmodule
