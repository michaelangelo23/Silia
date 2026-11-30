# 8086 Multi-Unit Cold-Storage Temperature Monitor and Alarm

**Group:** Silia (CpE 3104 - Microprocessors)
**Members:** Aaron James Monte Siat, Heaven Harley Silay, Mickel Angelo Castroverde
**Instructor:** Engr. Marlowe Edgar Burce

## Overview

An Intel **8086** minimum-mode microprocessor system (**simulated at 500 kHz CPU / 25 kHz PIT clock in Proteus 9.2 for real-time responsiveness; target hardware 5 MHz via an 8284A clock generator with a 15 MHz crystal and 2.5 MHz PCLK**) supervising **three independent cold-storage units** with distinct temperature profiles, per-unit door-open detection, independent `12 V` cooling relays with integer hysteresis (`ON >= Thigh`, `OFF <= max(Thigh - 2 C, Tlow)`), a `20x4` alphanumeric LCD (`LM044L`), a PIN-protected `3x4` keypad (`MM74C922`), global and per-unit status LEDs, a gated `5 V` alarm buzzer (active DC `BUZ1` `BUZZER` `800 Hz`/`11025` driven by steady-HIGH PIT `OUT2` in Proteus 9.2; passive `2.0 kHz` sounder `BZ1` on the target KiCad PCB), and battery-backed `DS12887` NVRAM configuration and excursion logging.

| Unit | Storage Profile | Default Band | Relay Hysteresis (ON / OFF) | ADC Port | KiCad Ref | Proteus Ref |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **Unit 1** | Vaccine Fridge | `+2 C` to `+8 C` | `>= +8 C` / `<= +6 C` | `88H` | `U11` (`LM35`: `U13A`) | `U25` (`LM35`: `U28`) |
| **Unit 2** | Fresh Chiller | `+1 C` to `+4 C` | `>= +4 C` / `<= +2 C` | `B0H` | `U27` (`LM35`: `U13B`) | `U26` (`LM35`: `U29`) |
| **Unit 3** | Deep Freezer | `-20 C` to `0 C` (thaw band) | `>= 0 C` / `<= -2 C` | `B8H` | `U28` (`LM35`: `U13C`) | `U27` (`LM35`: `U30`) |

**Analog Sensing Notes:**
* **Unit 1 & Unit 2:** Single-supply `LM35` (`VIN- = GND`) spans `0 C` to `+127 C` (clamped at `+127 C` in firmware). The basic `LM35` single-supply accuracy floor is `+2 C`; Unit 2 uses `Tlow = +1 C` so a drop to `0 C` triggers a low-side alarm.
* **Unit 3 (Freezer):** Sensing span `-30 C` to `+70 C` (`T = min(D_ADC, 129) - 30`) via two `1N4148` ground-lift diodes + `4.7 kOhm` `+5 V` bias pull-up (`KiCad: R_FRZ3`, `Proteus: R25 = 4.7 kOhm`) and a resistive `VIN-` offset divider (`Proteus: R12 = 10 kOhm / R13 = 2.46 kOhm`, `VIN- = 0.987 V`; `KiCad Rev v4.1: R_FRZ1 = 10 kOhm / R_FRZ2 = 2.45 kOhm`, `VIN- = 0.984 V`). KiCad Rev `v4.1` powers `U13C.+VS` from `+12 V` for silicon headroom (`LM35/LM35A/LM35C` grade).
* **Designator Collision Note:** `U27` is **Unit 2 ADC** in KiCad but **Unit 3 ADC** in Proteus; `U22` is **DS12887** in KiCad but **8255A #2** in Proteus. See **Annex A** of `docs/Silia_MSP_Systems_Design_v3.pdf` for the complete Proteus-to-KiCad reference designator cross-map.

## Repository Structure

```text
Silia/
|-- docs/
|   |-- Silia_MSP_Proposal_Round3.pdf           # Combined Case Study v3 + Systems Design v3 (17 pages)
|   |-- Silia_MSP_Case_Study_Report_v3.docx     # Case Study Report (v3.0, DOCX & PDF)
|   |-- Silia_MSP_Case_Study_Report_v3.pdf
|   |-- Silia_MSP_Systems_Design_v3.docx        # Systems Design Specification (v3.0, DOCX & PDF)
|   |-- Silia_MSP_Systems_Design_v3.pdf
|   |-- Silia_MSP_Proposal_Round2.pdf           # Archived Round 2 submission (13 pages)
|   |-- Silia_MSP_Case_Study_Report_v2.docx     # Archived v2.0 documents
|   |-- Silia_MSP_Case_Study_Report_v2.pdf
|   |-- Silia_MSP_Systems_Design_v2.docx
|   `-- Silia_MSP_Systems_Design_v2.pdf
|-- firmware/
|   |-- main.asm                                # 8086 MASM 6.14 firmware (2,302 lines, 58,833 B)
|   |-- Build_Firmware.bat                      # Automated build script (ml.exe + link16.exe)
|   `-- Debug/
|       `-- Debug.exe                           # Compiled 16-bit DOS MZ binary (26,572 B, CodeView)
|-- kicad/
|   |-- Silia_8086_ColdStorage.kicad_pro        # KiCad 10.0 project (Rev v4.1)
|   |-- Silia_8086_ColdStorage.kicad_sch        # Full pin-by-pin schematic (Rev v4.1, 2026-11-26)
|   |-- Silia_Project.kicad_sym                 # Project symbol library
|   |-- sym-lib-table
|   |-- Silia_8086_ColdStorage.pdf              # Vector PDF export (Rev v4.1)
|   `-- erc.rpt                                 # KiCad 10.0.4 ERC report (0 Errors, 49 Warnings)
|-- proteus/
|   |-- FinalProject.pdsprj                     # Proteus 9.2 VSM project file (87,323 B, portable)
|   `-- FinalProject.pdf                        # Proteus schematic PDF export (81,935 B)
|-- schematics/                                 # Archived legacy 1-unit schematics (superseded reference)
|   |-- Silia_Proteus_Full_Circuit_Master.pdf   # Legacy 1-unit master schematic (predates 3-unit redesign)
|   `-- Silia_Proteus_Circuit_Design.pdf        # Legacy 1-unit 2-sheet schematic (differs on PA5/PA6/PC2)
|-- .gitignore
`-- README.md
```

**Note on `schematics/*.pdf` (Archived Reference):** The two PDFs in `schematics/` are archived legacy 1-unit schematics from an earlier iteration (different `PA5`/`PA6`/`PC2` assignments, legacy `SW_RST`, and `J1`/`J2` jumpers). They are preserved for historical reference only; the authoritative 3-unit schematics are `kicad/Silia_8086_ColdStorage.kicad_sch` (Rev `v4.1`, exported to `kicad/Silia_8086_ColdStorage.pdf`) and `proteus/FinalProject.pdsprj`.

**KiCad ERC Status (`kicad/erc.rpt`, KiCad `10.0.4`):** **0 Errors, 49 Warnings** with `single_global_label` and `four_way_junction` checks enabled (0 violations for both; only `SPICE model issue` and `footprint_filter` ignored). All 49 warnings are pre-existing graphical `net_not_bus_member` warnings where bus labels sit beside Zone 1-3 bus bars; all electrical nets connect via matching labels.

## I/O Port Map (`74LS138` Decoder: `U9` KiCad / `U8` Proteus)

I/O decoding checks `M/IO = 0`, `A7 = 1`, `A6 = 0`, `A0 = 0`, with `A5:A3` selecting `/Y0../Y7` (even-byte `D0-D7` transfers; `A15:A8` are not decoded, so `80H-BFH` aliases every `100H`).

| Decoder Output | Address Range | KiCad Ref | Proteus Ref | Device & Purpose |
| :--- | :--- | :--- | :--- | :--- |
| `/Y0` | `80H-86H` | `U10` | `U20` | `8255A #1` (ctrl `90H`): Keypad (`PA0-PA3`), `DA` (`PA4`), `ACK` (`PA5` active-low); `20x4` LCD (`PB0-PB7`, `PC0=RS`, `PC1=E`); Buzzer Enable (`PC3`) & Global G/Y/R LEDs (`PC4-PC6`, written via foreground shadow register) |
| `/Y1` | `88H` | `U11` | `U25` | `ADC0804` Unit 1 Vaccine Fridge (`LM35`; Proteus `CLK = 64k`) |
| `/Y2` | `90H-96H` | `U14` | `U16` | `8253A` / `8253-5` PIT (Proteus `CLK2 = 25 kHz`; target PCB `2.5 MHz` PCLK): `C0` Mode 3 `/250` = `100.000 Hz` (`OUT0`), `C1` Mode 3 `/4` = `25.000 Hz` / `40 ms` (`OUT1` -> `IR1`, sw `/25` = exact `1.000000 s`), `C2` Mode 0 count `1` = steady-HIGH `OUT2` driving DC `BUZ1` |
| `/Y3` | `98H-9AH` | `U15` | `U17` | `8259A` PIC (`ICW4=01H` normal EOI, Specific EOIs `60H-63H`): `IR0` (Type `20H`, combined ADC EOC), `IR1` (Type `21H`, `25 Hz` / `40 ms` polling + sw `/25` = `1.000 Hz` tick), `IR2` (Type `22H`, ORed Doors `1..3`), `IR3` (Type `23H`, Keypad `DA`) |
| `/Y4` | `A0H-A2H` | `U22` | `U13` | `DS12887` RTC + `114 B` NVRAM: index `A0H` (`AS`), data `A2H` (`/CS`); config `0EH-1FH` (`18 B`) + excursion log `20H-7FH` (`12 x 8 B = 96 B`) |
| `/Y5` | `A8H-AEH` | `U25` | `U22` | `8255A #2` (ctrl `90H`): Unit 1-3 Door Sensors (`PA0-PA2`, `1=open`), Cooling Relays (`PB0-PB2`, `1=ON`), Per-Unit Red Alarm LEDs (`PC0-PC2`) |
| `/Y6` | `B0H` | `U27` | `U26` | `ADC0804` Unit 2 Fresh Chiller (`LM35`; Proteus `CLK = 64k`) |
| `/Y7` | `B8H` | `U28` | `U27` | `ADC0804` Unit 3 Deep Freezer (`LM35` + `2x 1N4148` bias; Proteus `CLK = 64k`) |

## Firmware and Build

* **Source & Binary:** `firmware/main.asm` (`2,302` lines, `58,833` bytes, 16-bit 8086 MASM syntax) compiles cleanly (`0` errors, `0` warnings) to `firmware/Debug/Debug.exe` (`26,572` bytes, 16-bit DOS MZ with CodeView `NB09` symbols). Both are synced into `proteus/FinalProject.pdsprj`.
* **Build Command:** Run `firmware\Build_Firmware.bat` (uses MASM 6.14 `ml.exe` + 16-bit `link16.exe` from `C:\masm32\bin\` or `PATH`):
  ```cmd
  cmd /c "firmware\Build_Firmware.bat"
  ```
* **Proteus Compiler Registration & Portability:** `proteus/FinalProject.pdsprj` stores a portable VSM Studio configuration (`FIRMWARE/8086_1.XML` with `IID="1"` and `BUILDPATH=""`) with embedded `main.asm` and `Debug.exe` synced to `firmware/`. In Proteus 9, run **System -> Compilers Configuration -> Check All** so VSM Studio detects `C:\masm32` before rebuilding inside Proteus.
* **Runtime Behavior & Controls:**
  * **Default PIN:** `1234` (wrong PIN holds `ACCESS DENIED!` for `1-2 s` non-blocking via 1 Hz ticks).
  * **Default Grace Delay:** `10 s` (stored in NVRAM; `out_secs` counts every faulted second and saturates at `5999 s` = `99:59`).
  * **Keypad (`3x4`):** Live screen `#` cycles Line 4 (`HH:MM:SS` clock -> U1/U2/U3 `Tmin/Tmax` with `---C/---C` pre-first-sample guard and `MM:SS`), `*` opens PIN prompt; Admin Menu: `1` View Logs (`#` next across wrapped 12-entry ring, `*` back), `2` Reset Logs/Alarms/Stats, `3` Edit Per-Unit Limits (`1/2` Tlow `-/+`, `3/4` Thigh `-/+`, `#` Save+Next, `*` Discard+Back; signed `-55 <= Tlow < Thigh <= 99`), `*` Exit.
  * **ACK Button (`PA5`, active-low) & Door Sensors (`PA0-PA2`, active-high):** Both are polled every **`40 ms`** inside `isr_ir1_1hz` (complementing instant `IR2` door-open interrupts) so short button presses are never missed during `HLT` or LCD redraws, opening a 2nd/3rd door while another is open updates LEDs/LCD within `<= 40 ms`, and closing a door clears `DOR`/door-only alarms immediately. `ACK` is falling-edge triggered and active only while at least one unit alarm is latched (`ack_dirty` defers all `ppi1_pc_shd` writes to foreground `main_loop`), silencing `BUZ1` while keeping Red LEDs ON and auto-clearing `ack_silence` whenever all alarms clear or a new unit latches an alarm.
  * **RTC Initialization & NVRAM Layout (`0EH-7FH`, `114 B`):** `rtc_init_cfg` converts 12-hr/binary `DS12887` time registers while `SET=1` in original mode, writes `Reg 0Bh = 82h` (`SET=1, DM=0, 24/12=1`) **before** committing converted 24-hr BCD registers, then clears `SET=0` (`02h`). `0EH-1FH` (`18 B`) = `'S','I'` magic, `grace_lim`, 4-byte ASCII PIN, `log_head`, `log_count`, `tlow[0..2]`, `thigh[0..2]`, 3 reserved bytes (bounds-validated on boot, restoring defaults on corruption); `20H-7FH` (`96 B`) = 12 x 8-byte records (`[0]` unit `1..3` | `10H` TMP | `20H` DOR, `[1]` signed temp C, `[2..6]` BCD `hr, min, sec, mon, day`, `[7]` `grace_lim`). `Tmin`, `Tmax`, and `out_secs` are volatile in SRAM.

## Proteus 9.2 Setup Notes

* **Simulation vs. Target Clocking & PIT Timing:** Proteus 9.2 has no `8284A` model. The saved project runs `U1` (`8086`) at **`CLOCK = 500 kHz`** (`CLOCK_EXT = 0`, internal clock) and **`CLK2 = 25 kHz`** into `U16` (`8253A` `CLK0`/`CLK2`) for smooth real-time simulation, while the target PCB design remains **`5.0 MHz`** via an `8284A` (`15.0 MHz` crystal, `2.5 MHz` PCLK). `U16` uses **Mode 3** on both `C0` (`36h`, `/250` = `100.000 Hz`) and `C1` (`76h`, `/4` = `25.000 Hz` / `40.000 ms`, software `tick_25hz = 25` -> exact `1.000000 s`) to avoid Proteus `8253A`'s Mode 2 `N+1` off-by-one bug, initialized right before PIC unmask so tick #1 is exact. `C2` uses **Mode 0** (`0B0h`, count `1`) so `OUT2` settles steady HIGH in `<= 40 us`, allowing `PC3` (`BUZZ_EN`) to gate steady DC to `Q1`/`BUZ1` (`BUZZER`, `FREQ = 800 Hz`, `SAMPLERATE = 11025`, `BUFFERTIME = 200 ms`) with zero `2.08 kHz` SPICE chopping. Firmware `delay_short` (`cx = 2`) and `delay_long` (`cx = 250`) are tuned for `500 kHz` (retaining `>10x` margin over HD44780's `37 us` command time), and `chk_idle_hlt` uses atomic `sti; hlt` between interrupts.
* **8086 Memory Mode:** The Proteus project uses `Internal Memory Size = 0x10000` (Cheat Mode) to execute `Debug.exe` directly on `U1`. `i8086.DLL` emits `Warning! DMA controllers will work incorrectly with internal memory! [U1]` unconditionally in Cheat Mode; this message is benign because the design has no DMA controller. `Debug.exe` is a relocatable DOS MZ executable and is **not** a flat EPROM image (`FFFF0H` reset vector + ROM-to-RAM data copy are future PCB work).
* **Saved Schematic, Real-Time Tuning & Portability State (`FinalProject.pdsprj`):**
  * **Motorola RTC Glue (`U31` `74LS00`):** `U31:A` drives `RTC_DS = ~(/RD & /WR)`; **`U31:B` inputs (pins 4 & 5) are wired to `DT/$R$` (`U1` pin 27) and output directly to `RTC_RW = ~DT/$R$`**, with redundant `U31:C` (`RTC_WR_N`) removed. This provides `~2 us` write setup and `~1 us` hold around `/WR`, eliminating the 10 ns `U31:B+C` race that previously caused spurious Motorola reads, frozen RTC `00:05:16`, and silent NVRAM corruption.
  * **ADC Clocks & Trace Cleanup:** `U25`, `U26`, `U27` (`ADC0804`) are set to `INTCLK = 1`, **`CLK = 64k`** (10x reduction from `640k`). Shadowed duplicate hidden trace properties are cleaned on `U17` (`TRACE_GENERAL=0`, `TRACE_COMMANDS=0`), `U13` (`TRACE=0`, `TRACE_WR=0`, `TRACE_RD=0`), and `U1` (`TRACE_BIU=0`, `TRACE_INT=0`, `TRACE_TIMINGS=0`) to silence Simulation Log spam.
  * **Unit 3 Freezer Calibration & Default Setpoints:** `R25 = 4.7 kOhm`, `R12 = 10 kOhm`, **`R13 = 2.46 kOhm`** (`VIN- = 0.987 V`, `VREF_1V28 = +1.28 V`); default sensor setpoints `U28 = 5.0 C`, `U29 = 2.0 C`, `U30 = -3.0 C`.
  * **Door Sensors & ACK Button:** `SW_DOOR1..3` (`SW-SPST`, saved `STATE = 1`) simulate doors via `10 kOhm` pull-ups into `LM393` comparators (**closed = Door CLOSED (`0`), open = Door OPEN (`1`)**). `ACK_BTN` (`PA5`, active-low) uses a **momentary `BUTTON` (`STATE = 0`, replacing latching `SW1` `SW-SPST`)** with pull-up **`R1` (`10 kOhm`) set to `{PRIMITIVE=DIGITAL}`** (zero SPICE load on `ACK_BTN`).
  * **SPICE Simulator Options:** `ROOT.DSN` retains `DEFAULTS=2` ("Settings for Better Accuracy": `RELTOL=0.0001`, `TRTOL=1`, `GMIN=1e-15`). If extra CPU headroom is needed on slower PCs, select **System -> Set Simulator Options -> SPICE Options -> Load "Default Settings"** (`DEFAULTS=0`: `RELTOL=0.001`, `TRTOL=7`, `GMIN=1e-12`).
  * **Archive Portability & Size:** `FIRMWARE/8086_1.XML` uses `IID="1"` and `BUILDPATH=""`, and `SCRIPTS/PROPILOT.XML` is trimmed to a clean `110 B` empty XML (down from `12.8 MB`, avoiding `LxlCore.dll` crashes and reducing `FinalProject.pdsprj` from `2.06 MB` to `87.3 KB`).

## Recent Changes (2026-11-30)

* **Firmware (`firmware/main.asm`, `firmware/Debug/Debug.exe`):**
  * Switched PIT `C0`/`C1` to Mode 3 (`36h` `/250`, `76h` `/4` -> exact `25.000 Hz` / `40.000 ms`, `tick_25hz = 25` -> exact `1.000000 s`), initialized right before PIC unmask to avoid Proteus `8253A` Mode 2 `N+1` drift (`110 ms` / `1.10 s`) and stale boot ticks.
  * Switched PIT `C2` to Mode 0 (`0B0h`, count `1`) for steady-HIGH `OUT2`, eliminating `2.083 kHz` chopping of DC `BUZ1` (fixing both audio clicking and ~65x alarm SPICE slowdown).
  * Added `40 ms` `IR1` ISR polling for `PA5` (`ACK_BTN` -> `ack_dirty`, foreground-only `ppi1_pc_shd`) and `PA0-PA2` (`SW_DOOR1..3` vs `door_prev` -> `door_dirty`, instant multi-door updates, immediate clear of fault-free units, and `ack_silence` auto-reset when all alarms clear).
  * Fixed `rtc_init_cfg` register write order so `Reg 0Bh = 82h` (`SET=1, DM=0, 24/12=1`) is written before converted 24-hr BCD registers in both BCD and binary paths.
  * Added atomic `chk_idle_hlt` (`sti; hlt`) and tuned `delay_short` (`cx = 2`), `delay_long` (`cx = 250`), and `rtc_por_lp` (`cx = 3`) for `500 kHz` CPU; rebuilt cleanly with MASM 6.14 + LINK16 (`2,302` lines / `58,833 B` -> `26,572 B` `Debug.exe`, `0` errors, `0` warnings).
* **Proteus Schematic & Simulator (`proteus/FinalProject.pdsprj`, `proteus/FinalProject.pdf`):**
  * Rewired `U31:B` inputs to `DT/$R$` (`U1` pin 27) driving `RTC_RW` directly and deleted redundant `U31:C` (`RTC_WR_N`), fixing the 10 ns Motorola bus-contention bug that froze `DS12887` at `00:05:16` and wiped NVRAM writes.
  * Lowered `U1` to `500 kHz`, `CLK2` to `25 kHz`, and `U25..U27` (`ADC0804`) internal clocks to `CLK = 64k`; cleaned shadowed duplicate trace properties on `U17`, `U13`, and `U1`.
  * Calibrated Unit 3 freezer divider to `R25 = 4.7 kOhm` / `R13 = 2.46 kOhm`, tuned `BUZ1` (`BUZZER`) to `FREQ = 800 Hz` / `SAMPLERATE = 11025`, replaced latching `SW1` (`SW-SPST`) with momentary `BUTTON` (`STATE = 0`), set `R1` to `PRIMITIVE = DIGITAL`, and exported updated `proteus/FinalProject.pdf` (`81,935 B`).
* **VSM Studio Portability:**
  * Set `FIRMWARE/8086_1.XML` to `IID="1"` and `BUILDPATH=""`, synced embedded `main.asm` and `Debug.exe` to `firmware/`, and trimmed bloated `12.8 MB` `SCRIPTS/PROPILOT.XML` to `110 B` (`FinalProject.pdsprj`: `2,061,346 B -> 87,323 B`).
