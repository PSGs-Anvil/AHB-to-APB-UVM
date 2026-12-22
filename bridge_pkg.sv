package bridge_pkg;
    import uvm_pkg::*;
    `include "uvm_macros.svh"

    class transfer extends uvm_sequence_item;
        `uvm_object_utils(transfer)
        rand bit wr;
        rand bit [31:0] addr, data;
        constraint mapped { addr[31:8] == 0; addr[1:0] == 0; }
        bit sel = 1;
        bit [1:0] trans = 2'b10;
        function new(string name="transfer");
            super.new(name);
        endfunction
    endclass

    class traffic extends uvm_sequence #(transfer);
        `uvm_object_utils(traffic)
        function new(string name="traffic");
            super.new(name);
        endfunction

        task send(bit wr, bit [31:0] addr, bit [31:0] data=0,
                  bit sel=1, bit [1:0] trans=2'b10);
            transfer t = new();
            start_item(t);
            t.wr = wr;
            t.addr = addr;
            t.data = data;
            t.sel = sel;
            t.trans = trans;
            finish_item(t);
        endtask

        task body();
            send(0, 'h20);
            send(1, 'h24, 'habcd1234);
            send(1, 'h28, 'hdeadbeef);
            send(0, 'h24);
            send(0, 'h28);
            send(1, 'h24, '1, 0);
            send(1, 'h24, '1, 1, 0);
            send(0, 'h24);
            repeat (300) begin
                transfer t = new();
                start_item(t);
                if (!t.randomize()) `uvm_fatal("RAND","Randomization failed")
                finish_item(t);
            end
            for (int i=0; i<64; i++) send(0, i*4);
            send(0, 0, 0, 0, 0);
        endtask
    endclass

    class ahb_driver extends uvm_driver #(transfer);
        `uvm_component_utils(ahb_driver)
        virtual bridge_if vif;
        function new(string name, uvm_component parent);
            super.new(name,parent);
        endfunction
        task run_phase(uvm_phase phase);
            bit [31:0] data_phase;
            wait (vif.hresetn);
            forever begin
                seq_item_port.get_next_item(req);
                @(negedge vif.hclk);
                vif.hselapb = req.sel;
                vif.htrans = req.trans;
                vif.hwrite = req.wr;
                vif.haddr = req.addr;
                // The previous address owns this data phase.
                vif.hwdata = data_phase;
                do @(posedge vif.hclk); while (vif.hready !== 1);
                data_phase = req.data;
                seq_item_port.item_done();
            end
        endtask
    endclass

    class sample_t extends uvm_sequence_item;
        logic valid, wr, ready, resp, sel, en, pwr;
        logic [31:0] addr, wd, rd, pa, pd, pr;
        function new();
            super.new("sample");
        endfunction
    endclass

    class bus_monitor extends uvm_monitor;
        `uvm_component_utils(bus_monitor)
        virtual bridge_if vif;
        uvm_analysis_port #(sample_t) ap;
        function new(string name, uvm_component parent);
            super.new(name,parent);
            ap = new("ap",this);
        endfunction
        task run_phase(uvm_phase phase);
            forever begin
                @(posedge vif.hclk);
                if (vif.hresetn) begin
                    sample_t s = new();
                    s.valid = vif.hselapb && vif.htrans[1];
                    s.wr = vif.hwrite;
                    s.addr = vif.haddr;
                    s.wd = vif.hwdata;
                    s.rd = vif.hrdata;
                    s.ready = vif.hready;
                    s.resp = vif.hresp;
                    s.sel = vif.psel;
                    s.en = vif.penable;
                    s.pwr = vif.pwrite;
                    s.pa = vif.paddr;
                    s.pd = vif.pwdata;
                    s.pr = vif.prdata;
                    ap.write(s);
                end
            end
        endtask
    endclass

    class scoreboard extends uvm_scoreboard;
        `uvm_component_utils(scoreboard)
        uvm_analysis_imp #(sample_t, scoreboard) sink;
        bit [31:0] model[0:63], addr, data;
        bit wr, previous;
        bit [3:0] pairs;
        int remaining, completed, reads, writes;

        function new(string name, uvm_component parent);
            super.new(name,parent);
            sink = new("sink",this);
        endfunction

        function void write(sample_t s);
            if ({s.ready,s.resp,s.sel,s.en} !==
                {remaining<=1,1'b0,remaining inside {1,2},remaining==1})
                `uvm_fatal("PHASE",$sformatf("Unexpected controls at %0t",$time))
            if (remaining == 3) data = s.wd;
            if (remaining inside {1,2}) begin
                if (s.pa !== addr || s.pwr !== wr || (wr && s.pd !== data))
                    `uvm_fatal("APB",$sformatf("Expected addr=%h wr=%b data=%h, got %h %b %h",
                                              addr,wr,data,s.pa,s.pwr,s.pd))
            end
            if (remaining == 1) begin
                if (wr) begin
                    model[addr[7:2]] = data;
                    writes++;
                end else begin
                    if (s.pr !== model[addr[7:2]] || s.rd !== model[addr[7:2]])
                        `uvm_fatal("READ",$sformatf("addr=%h expected=%h APB=%h AHB=%h",
                                                  addr,model[addr[7:2]],s.pr,s.rd))
                    reads++;
                end
                completed++;
                previous = wr;
                if (s.valid) pairs[{previous,s.wr}] = 1;
            end
            if (remaining > 0) remaining--;
            if (s.ready && s.valid) begin
                addr = s.addr;
                wr = s.wr;
                remaining = wr ? 3 : 2;
            end
        endfunction

        function void check_phase(uvm_phase phase);
            if (remaining || completed != 370 || pairs != 4'b1111)
                `uvm_error("COUNT",$sformatf("completed=%0d pending=%0d pairs=%b",completed,remaining,pairs))
            `uvm_info("TOTAL",$sformatf("reads=%0d writes=%0d pairs=%b",reads,writes,pairs),UVM_LOW)
        endfunction
    endclass

    class bridge_test extends uvm_test;
        `uvm_component_utils(bridge_test)
        uvm_sequencer #(transfer) seqr;
        ahb_driver drv;
        bus_monitor mon;
        scoreboard sb;
        virtual bridge_if vif;
        function new(string name, uvm_component parent);
            super.new(name,parent);
        endfunction
        function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            if (!uvm_config_db#(virtual bridge_if)::get(this,"","vif",vif))
                `uvm_fatal("VIF","Missing bridge interface")
            seqr = new("seqr",this);
            drv = ahb_driver::type_id::create("drv",this);
            mon = bus_monitor::type_id::create("mon",this);
            sb = scoreboard::type_id::create("sb",this);
            drv.vif = vif;
            mon.vif = vif;
        endfunction
        function void connect_phase(uvm_phase phase);
            drv.seq_item_port.connect(seqr.seq_item_export);
            mon.ap.connect(sb.sink);
        endfunction
        task run_phase(uvm_phase phase);
            traffic seq = new();
            phase.raise_objection(this);
            seq.start(seqr);
            repeat (4) @(negedge vif.hclk);
            phase.drop_objection(this);
        endtask
    endclass
endpackage
