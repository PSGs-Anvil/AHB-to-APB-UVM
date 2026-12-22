# AHB-Lite to APB verification with UVM

The first two writes are to 0x24 and 0x28. When AHB presents 0x28, the write data on the bus is still 0xABCD1234 for 0x24. A driver that changes address and data together can miss exactly the bug this test is meant to catch.

## Running the test

Use Questa with UVM 1.2 available and run `vsim -c -do run.do` from this directory. The script logs the interface to the waveform database. In the GUI, line up `haddr`, `hwdata`, `hready`, `paddr`, `pwdata`, `psel` and `penable`.

A passing run requires **370 completed transfers**, `pairs=1111` and zero UVM errors or fatals. These are the expected results. Vivado 2018.2 completed static elaboration here but stopped at the UVM library's sequence start task before simulation.

## What gets checked

[The sequence and components](bridge_pkg.sv) use a single clock. The driver holds the next address through stalls. The monitor samples both buses on rising edges and sends each cycle to the scoreboard. The scoreboard predicts timing from the accepted AHB request.

| Cycles after acceptance | Read | Write |
| --- | --- | --- |
| 1 | APB setup | Capture AHB write data |
| 2 | APB access and return data | APB setup |
| 3 | | APB access |

The scoreboard finishes the current access before counting a new address on the same edge. Four bits record adjacent RR, RW, WR and WW pairs. A separate 64-word model tracks expected contents from the AHB side. Both the APB and AHB read data must match it.

Six directed transfers check the initial zero, two writes and three reads. A deselected write and an IDLE cycle must have no effect. Then 300 randomized aligned transfers exercise the 256-byte window before the test reads all 64 words back.

[The peripheral](top.sv) starts at zero and always completes in one access cycle. The RTL has no PREADY or PSLVERR inputs. The test covers single word transfers and OKAY responses.

## Sources

- [Original bridge RTL and waveform](https://github.com/PSGs-Anvil/AHB-to-APB-Bridge). The RTL is unchanged. This test initializes RAM to zero, so the first read differs from the original waveform.
- [ALL ABOUT VLSI, controller state diagram at 9:16](https://www.youtube.com/watch?v=6XnxVq9MWAM&t=556s), credited in the original project.
- [Accellera UVM reference materials](https://www.accellera.org/downloads/standards/uvm).
