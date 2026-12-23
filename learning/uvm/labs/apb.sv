interface apb_if(input logic clk);
  logic rst_n, sel, enable, wr;
  logic [7:0] addr;
  logic [31:0] wdata, rdata;
  logic ready, err;
endinterface

// Deliberately small APB3-style peripheral. One wait edge for each transfer.
// Errors leave the corresponding storage unchanged. Addresses are byte offsets.
module apb_peripheral(apb_if p, input int fault);
  logic waited;
  logic [7:0] ctrl, flags, mem[0:1];
  logic rp, wp;
  logic [1:0] used;
  assign p.ready = waited;
  always_comb begin
    p.rdata = '0;
    p.err = 0;
    if (p.sel && p.enable && p.ready) begin
      case (p.addr)
        8'h00: p.rdata[7:0] = ctrl;
        8'h04: begin
          p.err = p.wr ? used==2 : used==0;
          if (!p.wr && !p.err)
            p.rdata[7:0] = mem[(fault==4 && used==2) ? !rp : rp];
        end
        8'h08: begin p.rdata[1:0] = used; p.err = p.wr && (fault!=7); end
        8'h0C: p.rdata[7:0] = flags;
        default: p.err = 1;
      endcase
    end
  end
  always_ff @(posedge p.clk) begin
    if (!p.rst_n) begin
      waited <= 0; ctrl <= 0; flags <= 8'h0F;
      used <= 0; rp <= 0; wp <= 0;
    end else begin
      waited <= p.sel && p.enable && !p.ready;
      if (p.sel && p.enable && p.ready && !p.err) begin
        case (p.addr)
          0: if (p.wr) ctrl <= p.wdata[7:0] & ((fault==5) ? 8'h7F : 8'hFF);
          4: if (p.wr) begin
               mem[wp] <= p.wdata[7:0]; wp <= !wp; used <= used+1;
             end else begin
               rp <= !rp; used <= used-1;
             end
          12: if (p.wr)
            flags <= flags & ((fault==6) ? p.wdata[7:0] : ~p.wdata[7:0]);
          default: ;
        endcase
      end
    end
  end
endmodule
