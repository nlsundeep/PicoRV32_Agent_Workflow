// This is free and unencumbered software released into the public domain.
//
// Anyone is free to copy, modify, publish, use, compile, sell, or
// distribute this software, either in source code form or as a compiled
// binary, for any purpose, commercial or non-commercial, and by any
// means.

`timescale 1 ns / 1 ps

module testbench #(
	parameter [ 0:0] RV32F_TEST = 0,
	parameter [ 0:0] RV32F_MEM_TEST = 0,
	parameter [ 0:0] RV32F_MOVE_TEST = 0,
	parameter [ 0:0] RV32F_SGNJ_TEST = 0,
	parameter [ 0:0] RV32F_MINMAX_TEST = 0,
	parameter [ 0:0] WFI_TEST = 0,
	parameter [ 0:0] CSR_TEST = 0,
	parameter [ 0:0] ECALL_TEST = 0,
	parameter [ 0:0] IRQ_TEST = 0,
	parameter [ 0:0] ILLEGAL_TEST = 0
);
	reg clk = 1;
	reg resetn = 0;
	wire trap;
	reg [31:0] irq = 0;
	wire sleep;
	integer wfi_sleep_cycles = 0;
	reg wfi_woken = 0;
	reg irq_acked = 0;

	always #5 clk = ~clk;

	initial begin
		if ($test$plusargs("vcd")) begin
			$dumpfile("testbench.vcd");
			$dumpvars(0, testbench);
		end
		repeat (100) @(posedge clk);
		resetn <= 1;
		repeat (1000) @(posedge clk);
		if (RV32F_TEST)
			$display("RV32F CSR TEST TIMEOUT");
		if (RV32F_MEM_TEST)
			$display("RV32F MEM TEST TIMEOUT");
		if (RV32F_MOVE_TEST)
			$display("RV32F MOVE TEST TIMEOUT");
		if (RV32F_SGNJ_TEST)
			$display("RV32F SGNJ TEST TIMEOUT");
		if (RV32F_MINMAX_TEST)
			$display("RV32F MINMAX TEST TIMEOUT");
		if (WFI_TEST)
			$display("WFI TEST TIMEOUT");
		if (CSR_TEST)
			$display("CSR TEST TIMEOUT");
		if (ECALL_TEST)
			$display("ECALL TEST TIMEOUT");
		if (IRQ_TEST)
			$display("IRQ TEST TIMEOUT");
		if (ILLEGAL_TEST)
			$display("ILLEGAL TEST TIMEOUT");
		$finish;
	end

	wire mem_valid;
	wire mem_instr;
	reg mem_ready;
	wire [31:0] mem_addr;
	wire [31:0] mem_wdata;
	wire [3:0] mem_wstrb;
	reg  [31:0] mem_rdata;

	always @(posedge clk) begin
		if (mem_valid && mem_ready) begin
			if (mem_instr)
				$display("ifetch 0x%08x: 0x%08x", mem_addr, mem_rdata);
			else if (mem_wstrb)
				$display("write  0x%08x: 0x%08x (wstrb=%b)", mem_addr, mem_wdata, mem_wstrb);
			else
				$display("read   0x%08x: 0x%08x", mem_addr, mem_rdata);
		end
	end

	picorv32 #(
		.ENABLE_RV32F(RV32F_TEST || RV32F_MEM_TEST || RV32F_MOVE_TEST || RV32F_SGNJ_TEST || RV32F_MINMAX_TEST),
		.ENABLE_IRQ(WFI_TEST || CSR_TEST || ECALL_TEST || IRQ_TEST || ILLEGAL_TEST)
	) uut (
		.clk         (clk        ),
		.resetn      (resetn     ),
		.trap        (trap       ),
		.mem_valid   (mem_valid  ),
		.mem_instr   (mem_instr  ),
		.mem_ready   (mem_ready  ),
		.mem_addr    (mem_addr   ),
		.mem_wdata   (mem_wdata  ),
		.mem_wstrb   (mem_wstrb  ),
		.mem_rdata   (mem_rdata  ),
		.irq         (irq        ),
		.sleep       (sleep      )
	);

	reg [31:0] memory [0:255];
	integer i;

	initial begin
		for (i = 0; i < 256; i = i+1)
			memory[i] = 0;
		if (WFI_TEST) begin
			memory[0] = 32'h 00800293; //       addi    x5,x0,8
			memory[1] = 32'h 30429073; //       csrrw   x0,mie,x5
			memory[2] = 32'h 10500073; //       wfi
			memory[3] = 32'h 02a00113; //       addi    x2,x0,42
			memory[4] = 32'h 3e002c23; //       sw      x0,1016(x0)   (done)
		end else if (CSR_TEST) begin
			memory[0] = 32'h 05500093; //       addi    x1,x0,0x55
			memory[1] = 32'h 34009173; //       csrrw   x2,mscratch,x1
			memory[2] = 32'h 340021f3; //       csrrs   x3,mscratch,x0
			memory[3] = 32'h 34056273; //       csrrsi  x4,mscratch,10
			memory[4] = 32'h 3407f2f3; //       csrrci  x5,mscratch,15
			memory[5] = 32'h 3400b373; //       csrrc   x6,mscratch,x1
			memory[6] = 32'h 340fd3f3; //       csrrwi  x7,mscratch,31
			memory[7] = 32'h 30102473; //       csrrs   x8,misa,x0
			memory[8] = 32'h f11024f3; //       csrrs   x9,mvendorid,x0
			memory[9] = 32'h 34409573; //       csrrw   x10,mip,x1    (write ignored)
			memory[10] = 32'h 344025f3; //      csrrs   x11,mip,x0
			memory[11] = 32'h 34002673; //      csrrs   x12,mscratch,x0
			memory[12] = 32'h 3e002c23; //      sw      x0,1016(x0)   (done)
		end else if (ECALL_TEST) begin
			memory[0] = 32'h 00100093; //       addi    x1,x0,1
			memory[1] = 32'h 30046073; //       csrrsi  x0,mstatus,8  (MIE=1)
			memory[2] = 32'h 00000073; //       ecall
			memory[3] = 32'h 0240006f; //       jal     x0,+36        (to 0x30, after mret)
			memory[4] = 32'h 342021f3; // 0x10: csrrs   x3,mcause,x0  (handler @ mtvec)
			memory[5] = 32'h 34102273; //       csrrs   x4,mepc,x0
			memory[6] = 32'h 300022f3; //       csrrs   x5,mstatus,x0
			memory[7] = 32'h 00420313; //       addi    x6,x4,4
			memory[8] = 32'h 34131073; //       csrrw   x0,mepc,x6
			memory[9] = 32'h 30200073; //       mret
			memory[12] = 32'h 02a00113; // 0x30: addi   x2,x0,42
			memory[13] = 32'h 300023f3; //      csrrs   x7,mstatus,x0
			memory[14] = 32'h 3e002c23; //      sw      x0,1016(x0)   (done)
		end else if (IRQ_TEST) begin
			memory[0] = 32'h 00800293; //       addi    x5,x0,8
			memory[1] = 32'h 30429073; //       csrrw   x0,mie,x5
			memory[2] = 32'h 30046073; //       csrrsi  x0,mstatus,8  (MIE=1; irq[3] held high by TB)
			memory[3] = 32'h 0140006f; //       jal     x0,+20        (to 0x20, after mret)
			memory[4] = 32'h 342021f3; // 0x10: csrrs   x3,mcause,x0  (handler @ mtvec)
			memory[5] = 32'h 34402473; //       csrrs   x8,mip,x0
			memory[6] = 32'h 3e002823; //       sw      x0,1008(x0)   (ack: TB drops irq[3])
			memory[7] = 32'h 30200073; //       mret
			memory[8] = 32'h 02a00113; // 0x20: addi    x2,x0,42
			memory[9] = 32'h 3e002c23; //       sw      x0,1016(x0)   (done)
		end else if (ILLEGAL_TEST) begin
			memory[0] = 32'h 0600000b; //       old custom0 maskirq encoding (now illegal)
			memory[1] = 32'h 02a00113; //       addi    x2,x0,42      (resume target)
			memory[2] = 32'h 3e002c23; //       sw      x0,1016(x0)   (done)
			memory[4] = 32'h 342021f3; // 0x10: csrrs   x3,mcause,x0  (handler @ mtvec)
			memory[5] = 32'h 34102273; //       csrrs   x4,mepc,x0
			memory[6] = 32'h 00420313; //       addi    x6,x4,4
			memory[7] = 32'h 34131073; //       csrrw   x0,mepc,x6
			memory[8] = 32'h 30200073; //       mret
		end else if (RV32F_MOVE_TEST) begin
			memory[0] = 32'h 123450b7; //       lui     x1,0x12345
			memory[1] = 32'h 67808093; //       addi    x1,x1,0x678
			memory[2] = 32'h f00081d3; //       fmv.w.x f3,x1
			memory[3] = 32'h e0018153; //       fmv.x.w x2,f3
			memory[4] = 32'h 00100073; //       ebreak
		end else if (RV32F_SGNJ_TEST) begin
			memory[0] = 32'h 08000093; //       addi    x1,x0,128
			memory[1] = 32'h 0000a087; //       flw     f1,0(x1)
			memory[2] = 32'h 0040a107; //       flw     f2,4(x1)
			memory[3] = 32'h 202081d3; //       fsgnj.s  f3,f1,f2
			memory[4] = 32'h 20209253; //       fsgnjn.s f4,f1,f2
			memory[5] = 32'h 2020a2d3; //       fsgnjx.s f5,f1,f2
			memory[6] = 32'h 00100073; //       ebreak
			memory[32] = 32'h 3f800000; // +1.0f
			memory[33] = 32'h bf800000; // -1.0f
		end else if (RV32F_MINMAX_TEST) begin
			memory[0] = 32'h 08000093; //       addi    x1,x0,128
			memory[1] = 32'h 0000a087; //       flw     f1,0(x1)
			memory[2] = 32'h 0040a107; //       flw     f2,4(x1)
			memory[3] = 32'h 282081d3; //       fmin.s  f3,f1,f2
			memory[4] = 32'h 28209253; //       fmax.s  f4,f1,f2
			memory[5] = 32'h 0080a287; //       flw     f5,8(x1)
			memory[6] = 32'h 28508353; //       fmin.s  f6,f1,f5
			memory[7] = 32'h 285283d3; //       fmin.s  f7,f5,f5
			memory[8] = 32'h 00102173; //       csrrs   x2,fflags,x0
			memory[9] = 32'h 00100073; //       ebreak
			memory[32] = 32'h 3f800000; // +1.0f
			memory[33] = 32'h c0000000; // -2.0f
			memory[34] = 32'h 7fc00000; // quiet NaN
		end else if (RV32F_MEM_TEST) begin
			memory[0] = 32'h 08000093; //       addi    x1,x0,128
			memory[1] = 32'h 0000a087; //       flw     f1,0(x1)
			memory[2] = 32'h 0010a227; //       fsw     f1,4(x1)
			memory[3] = 32'h 0040a107; //       flw     f2,4(x1)
			memory[4] = 32'h 00100073; //       ebreak
			memory[32] = 32'h deadbeef;
		end else if (RV32F_TEST) begin
			memory[0] = 32'h 01b00093; //       addi    x1,x0,27
			memory[1] = 32'h 00109173; //       csrrw   x2,fflags,x1
			memory[2] = 32'h 001021f3; //       csrrs   x3,fflags,x0
			memory[3] = 32'h 00500213; //       addi    x4,x0,5
			memory[4] = 32'h 002212f3; //       csrrw   x5,frm,x4
			memory[5] = 32'h 00202373; //       csrrs   x6,frm,x0
			memory[6] = 32'h 0ab00393; //       addi    x7,x0,171
			memory[7] = 32'h 00339473; //       csrrw   x8,fcsr,x7
			memory[8] = 32'h 003024f3; //       csrrs   x9,fcsr,x0
			memory[9] = 32'h 00400513; //       addi    x10,x0,4
			memory[10] = 32'h 001525f3; //      csrrs   x11,fflags,x10
			memory[11] = 32'h 00102673; //      csrrs   x12,fflags,x0
			memory[12] = 32'h 003026f3; //      csrrs   x13,fcsr,x0
			memory[13] = 32'h 00100073; //      ebreak
		end else begin
			memory[0] = 32'h 3fc00093; //       li      x1,1020
			memory[1] = 32'h 0000a023; //       sw      x0,0(x1)
			memory[2] = 32'h 0000a103; // loop: lw      x2,0(x1)
			memory[3] = 32'h 00110113; //       addi    x2,x2,1
			memory[4] = 32'h 0020a023; //       sw      x2,0(x1)
			memory[5] = 32'h ff5ff06f; //       j       <loop>
		end
	end

	wire tb_store = mem_valid && mem_ready && |mem_wstrb;
	wire tb_done = tb_store && mem_addr == 32'h 0000_03f8;
	wire tb_ack  = tb_store && mem_addr == 32'h 0000_03f0;

	always @(posedge clk) begin
		// interrupts are level-sensitive: hold the line until serviced
		if (WFI_TEST && resetn) begin
			if (sleep)
				wfi_sleep_cycles <= wfi_sleep_cycles + 1;
			else if (!wfi_woken)
				wfi_sleep_cycles <= 0;
			if (sleep && wfi_sleep_cycles >= 20) begin
				irq[3] <= 1;
				wfi_woken <= 1;
			end
			if (!sleep && wfi_woken)
				irq[3] <= 0;
		end
		if (IRQ_TEST && resetn) begin
			irq[3] <= !irq_acked;
			if (tb_ack)
				irq_acked <= 1;
		end
	end

	always @(posedge clk) begin
		if (WFI_TEST && tb_done) begin
			// wfi must sleep >=20 consecutive quiesced cycles (sleep implies
			// !mem_valid by construction), wake on held irq[3] with mie[3] set
			// while mstatus.MIE=0 (no trap taken), resume: x2=42, done-store
			if (!wfi_woken || uut.cpuregs[2] !== 32'h 0000002a) begin
				$display("WFI TEST FAILED");
				$display("woken=%b sleep_cycles=%0d x2=%08x (exp 0000002a)",
				         wfi_woken, wfi_sleep_cycles, uut.cpuregs[2]);
			end else begin
				$display("WFI TEST PASSED");
			end
			$finish;
		end
		if (CSR_TEST && tb_done) begin
			// mscratch round-trip through all six Zicsr forms, misa/mvendorid
			// reads, mip write-ignore (mip mirrors irq lines, TB drives 0)
			if (uut.cpuregs[2] !== 32'h 00000000 ||
			    uut.cpuregs[3] !== 32'h 00000055 ||
			    uut.cpuregs[4] !== 32'h 00000055 ||
			    uut.cpuregs[5] !== 32'h 0000005f ||
			    uut.cpuregs[6] !== 32'h 00000050 ||
			    uut.cpuregs[7] !== 32'h 00000000 ||
			    uut.cpuregs[8] !== 32'h 40000100 ||
			    uut.cpuregs[9] !== 32'h 00000000 ||
			    uut.cpuregs[11] !== 32'h 00000000 ||
			    uut.cpuregs[12] !== 32'h 0000001f) begin
				$display("CSR TEST FAILED");
				$display("x2=%08x x3=%08x x4=%08x x5=%08x x6=%08x",
				         uut.cpuregs[2], uut.cpuregs[3], uut.cpuregs[4], uut.cpuregs[5], uut.cpuregs[6]);
				$display("x7=%08x x8=%08x x9=%08x x11=%08x x12=%08x",
				         uut.cpuregs[7], uut.cpuregs[8], uut.cpuregs[9], uut.cpuregs[11], uut.cpuregs[12]);
			end else begin
				$display("CSR TEST PASSED");
			end
			$finish;
		end
		if (ECALL_TEST && tb_done) begin
			// ecall from MIE=1: handler sees mcause=11, mepc=ecall pc (0x8),
			// mstatus {MPP=11,MPIE=1,MIE=0}=0x1880; mret restores MIE -> 0x1888
			if (uut.cpuregs[3] !== 32'h 0000000b ||
			    uut.cpuregs[4] !== 32'h 00000008 ||
			    uut.cpuregs[5] !== 32'h 00001880 ||
			    uut.cpuregs[2] !== 32'h 0000002a ||
			    uut.cpuregs[7] !== 32'h 00001888) begin
				$display("ECALL TEST FAILED");
				$display("mcause=%08x (exp b) mepc=%08x (exp 8) mstatus_h=%08x (exp 1880) x2=%08x (exp 2a) mstatus_r=%08x (exp 1888)",
				         uut.cpuregs[3], uut.cpuregs[4], uut.cpuregs[5], uut.cpuregs[2], uut.cpuregs[7]);
			end else begin
				$display("ECALL TEST PASSED");
			end
			$finish;
		end
		if (IRQ_TEST && tb_done) begin
			// held irq[3] with mie[3]+MIE set: mcause=0x80000003, mip[3] seen
			// in handler, ack drops the line, mret resumes: x2=42
			if (uut.cpuregs[3] !== 32'h 80000003 ||
			    uut.cpuregs[8][3] !== 1'b1 ||
			    uut.cpuregs[2] !== 32'h 0000002a) begin
				$display("IRQ TEST FAILED");
				$display("mcause=%08x (exp 80000003) mip=%08x (exp bit3) x2=%08x (exp 2a)",
				         uut.cpuregs[3], uut.cpuregs[8], uut.cpuregs[2]);
			end else begin
				$display("IRQ TEST PASSED");
			end
			$finish;
		end
		if (ILLEGAL_TEST && tb_done) begin
			// removed custom0 op at pc=0 traps: mcause=2, mepc=0, resume x2=42
			if (uut.cpuregs[3] !== 32'h 00000002 ||
			    uut.cpuregs[4] !== 32'h 00000000 ||
			    uut.cpuregs[2] !== 32'h 0000002a) begin
				$display("ILLEGAL TEST FAILED");
				$display("mcause=%08x (exp 2) mepc=%08x (exp 0) x2=%08x (exp 2a)",
				         uut.cpuregs[3], uut.cpuregs[4], uut.cpuregs[2]);
			end else begin
				$display("ILLEGAL TEST PASSED");
			end
			$finish;
		end
		if (RV32F_MINMAX_TEST && trap) begin
			// fmin.s f3,f1,f2: min(+1.0,-2.0) => -2.0 = 0xc0000000
			// fmax.s f4,f1,f2: max(+1.0,-2.0) => +1.0 = 0x3f800000
			// fmin.s f6,f1,f5: one qNaN input => other operand (+1.0)
			// fmin.s f7,f5,f5: both NaN => canonical qNaN 0x7fc00000
			// x2 (fflags): qNaN inputs must not raise NV => 0
			if (uut.fpuregs[3] !== 32'h c0000000 ||
			    uut.fpuregs[4] !== 32'h 3f800000 ||
			    uut.fpuregs[6] !== 32'h 3f800000 ||
			    uut.fpuregs[7] !== 32'h 7fc00000 ||
			    uut.cpuregs[2] !== 32'h 00000000) begin
				$display("RV32F MINMAX TEST FAILED");
				$display("f3=%08x (exp c0000000) f4=%08x (exp 3f800000) f6=%08x (exp 3f800000) f7=%08x (exp 7fc00000) x2=%08x (exp 0)",
				         uut.fpuregs[3], uut.fpuregs[4], uut.fpuregs[6], uut.fpuregs[7], uut.cpuregs[2]);
			end else begin
				$display("RV32F MINMAX TEST PASSED");
			end
			$finish;
		end
		if (RV32F_SGNJ_TEST && trap) begin
			// fsgnj.s  f3,f1,f2: sign from f2(-1.0), magnitude of f1(+1.0) => -1.0 = 0xbf800000
			// fsgnjn.s f4,f1,f2: negated sign of f2(+1.0) applied to f1 => +1.0 = 0x3f800000
			// fsgnjx.s f5,f1,f2: XOR of signs (0^1=1) applied to f1 => -1.0 = 0xbf800000
			if (uut.fpuregs[3] !== 32'h bf800000 ||
			    uut.fpuregs[4] !== 32'h 3f800000 ||
			    uut.fpuregs[5] !== 32'h bf800000) begin
				$display("RV32F SGNJ TEST FAILED");
				$display("f3=%08x (exp bf800000) f4=%08x (exp 3f800000) f5=%08x (exp bf800000)",
				         uut.fpuregs[3], uut.fpuregs[4], uut.fpuregs[5]);
			end else begin
				$display("RV32F SGNJ TEST PASSED");
			end
			$finish;
		end
		if (RV32F_MOVE_TEST && trap) begin
			if (uut.cpuregs[1] !== 32'h 12345678 ||
			    uut.cpuregs[2] !== 32'h 12345678 ||
			    uut.fpuregs[3] !== 32'h 12345678) begin
				$display("RV32F MOVE TEST FAILED");
				$display("x1=%08x x2=%08x f3=%08x", uut.cpuregs[1], uut.cpuregs[2], uut.fpuregs[3]);
			end else begin
				$display("RV32F MOVE TEST PASSED");
			end
			$finish;
		end
		if (RV32F_MEM_TEST && trap) begin
			if (uut.fpuregs[1] !== 32'h deadbeef ||
			    uut.fpuregs[2] !== 32'h deadbeef ||
			    memory[33] !== 32'h deadbeef) begin
				$display("RV32F MEM TEST FAILED");
				$display("f1=%08x f2=%08x mem[33]=%08x", uut.fpuregs[1], uut.fpuregs[2], memory[33]);
			end else begin
				$display("RV32F MEM TEST PASSED");
			end
			$finish;
		end
		if (RV32F_TEST && trap) begin
			if (uut.cpuregs[2] !== 32'h 0000_0000 ||
			    uut.cpuregs[3] !== 32'h 0000_001b ||
			    uut.cpuregs[5] !== 32'h 0000_0000 ||
			    uut.cpuregs[6] !== 32'h 0000_0005 ||
			    uut.cpuregs[8] !== 32'h 0000_00bb ||
			    uut.cpuregs[9] !== 32'h 0000_00ab ||
			    uut.cpuregs[11] !== 32'h 0000_000b ||
			    uut.cpuregs[12] !== 32'h 0000_000f ||
			    uut.cpuregs[13] !== 32'h 0000_00af ||
			    uut.fcsr_fflags !== 5'h0f ||
			    uut.fcsr_frm !== 3'h5) begin
				$display("RV32F CSR TEST FAILED");
				$display("x2=%08x x3=%08x x5=%08x x6=%08x", uut.cpuregs[2], uut.cpuregs[3], uut.cpuregs[5], uut.cpuregs[6]);
				$display("x8=%08x x9=%08x x11=%08x x12=%08x x13=%08x", uut.cpuregs[8], uut.cpuregs[9], uut.cpuregs[11], uut.cpuregs[12], uut.cpuregs[13]);
				$display("fflags=%02x frm=%01x", uut.fcsr_fflags, uut.fcsr_frm);
			end else begin
				$display("RV32F CSR TEST PASSED");
			end
			$finish;
		end
	end

	always @(posedge clk) begin
		mem_ready <= 0;
		if (mem_valid && !mem_ready) begin
			if (mem_addr < 1024) begin
				mem_ready <= 1;
				mem_rdata <= memory[mem_addr >> 2];
				if (mem_wstrb[0]) memory[mem_addr >> 2][ 7: 0] <= mem_wdata[ 7: 0];
				if (mem_wstrb[1]) memory[mem_addr >> 2][15: 8] <= mem_wdata[15: 8];
				if (mem_wstrb[2]) memory[mem_addr >> 2][23:16] <= mem_wdata[23:16];
				if (mem_wstrb[3]) memory[mem_addr >> 2][31:24] <= mem_wdata[31:24];
			end
			/* add memory-mapped IO here */
		end
	end
endmodule
