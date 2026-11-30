# 8086 3-Unit Cold-Storage Temperature Monitor

- Group: Silia (USC CpE 3104 - Microprocessors)
- Members: Aaron James Monte Siat, Heaven Harley Silay, Mickel Angelo Castroverde
- Instructor: Engr. Marlowe Edgar Burce

An Intel 8086 minimum-mode system that monitors three cold-storage units with separate temperature bands, door sensors, and 12 V cooling relays. Live readings appear on a 20x4 LCD, a 3x4 keypad handles PIN-protected settings and log viewing, and a DS12887 RTC timestamps alarms and saves configuration in battery-backed NVRAM. This repository contains the 8086 MASM firmware, a runnable Proteus 9.2 simulation, a KiCad 10.0 schematic, and the course reports.

## Cold-Storage Units

Each cooling relay turns ON at or above `Thigh` and turns OFF at or below `max(Thigh - 2 C, Tlow)`.

| Unit | Profile | Default Range | Relay ON / OFF | ADC Port | KiCad (ADC / LM35) | Proteus (ADC / LM35) |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| Unit 1 | Vaccine Fridge | `+2 C` to `+8 C` | `+8 C` / `+6 C` | `88H` | `U11` / `U13A` | `U25` / `U28` |
| Unit 2 | Fresh Chiller | `+1 C` to `+4 C` | `+4 C` / `+2 C` | `B0H` | `U27` / `U13B` | `U26` / `U29` |
| Unit 3 | Deep Freezer | `-20 C` to `0 C` | `0 C` / `-2 C` | `B8H` | `U28` / `U13C` | `U27` / `U30` |

Notes on the sensors and reference designators:

- Unit 2 uses a `+1 C` lower threshold even though a basic single-supply LM35 bottoms out at `+2 C`, so a drop to `0 C` still triggers a low-temperature alarm. Units 1 and 2 clamp readings at `+127 C` in firmware.
- Unit 3 reads from `-30 C` to `+70 C` (`T = min(ADC, 129) - 30`) by lifting the LM35 ground through two 1N4148 diodes and a `4.7k` pull-up, paired with a `10k / 2.46k` divider (`R13` in Proteus, `R_FRZ2` in KiCad) setting `VIN- = 0.987 V`. KiCad powers `U13C` from `+12 V` instead of `+5 V` so a real LM35 keeps at least `4 V` across its supply pins.
- Component numbers differ between KiCad and Proteus. In particular, `U27` is the Unit 2 ADC in KiCad but the Unit 3 ADC in Proteus, and `U22` is the DS12887 in KiCad but `8255A #2` in Proteus. Annex A of `docs/Silia_MSP_Systems_Design_v3.pdf` has the full cross-reference map.

## Repository Layout

```text
Silia/
|-- docs/         # v3 Case Study, Systems Design, Round 3 proposal (plus archived v2 files)
|-- firmware/     # main.asm (MASM 6.14), Build_Firmware.bat, and prebuilt Debug/Debug.exe
|-- kicad/        # KiCad 10.0 schematic (Rev v4.2), project, symbol library, PDF, and erc.rpt
|-- proteus/      # Proteus 9.2 VSM project (FinalProject.pdsprj) and exported FinalProject.pdf
`-- schematics/   # Archived legacy 1-unit schematics (kept for reference only)
```

The two PDFs in `schematics/` come from an earlier single-unit prototype and are kept for history only. Use `kicad/Silia_8086_ColdStorage.kicad_sch` (Rev `v4.2`) and `proteus/FinalProject.pdsprj` for the current 3-unit circuit.

## I/O Port Map

A `74LS138` decoder (`U9` in KiCad, `U8` in Proteus) maps even I/O addresses `80H-BFH` when `M/IO = 0`, `A7 = 1`, `A6 = 0`, and `A0 = 0`, with `A5:A3` selecting `/Y0` through `/Y7`. Upper address bits `A15:A8` are not decoded.

| Output | Address | KiCad | Proteus | Device and Function |
| :--- | :--- | :--- | :--- | :--- |
| `/Y0` | `80H-86H` | `U10` | `U20` | `8255A #1` (ctrl `90H`): keypad `PA0-PA3`, `DA` (`PA4`), active-low `ACK` (`PA5`); 20x4 LCD (`PB0-PB7`, `PC0=RS`, `PC1=E`); buzzer gate (`PC3`) and global G/Y/R LEDs (`PC4-PC6`) |
| `/Y1` | `88H` | `U11` | `U25` | `ADC0804` for Unit 1 (Vaccine Fridge) |
| `/Y2` | `90H-96H` | `U14` | `U16` | `8253A` PIT: `C0` Mode 3 (`/250`, `100 Hz`), `C1` Mode 3 (`/4`, `25 Hz` / `40 ms` to `IR1`, divided by 25 in software for `1.000 s`), `C2` Mode 0 (count `1`, steady-HIGH `OUT2` for DC buzzer) |
| `/Y3` | `98H-9AH` | `U15` | `U17` | `8259A` PIC (types `20H-23H`, specific EOI): `IR0` combined ADC EOC, `IR1` 25 Hz timer, `IR2` ORed doors, `IR3` keypad `DA` |
| `/Y4` | `A0H-A2H` | `U22` | `U13` | `DS12887` RTC + 114 B NVRAM (`A0H` index `AS`, `A2H` data `/CS`), Motorola mode (`MOT = +5V`) via `74LS00` glue (`U29` KiCad / `U31:A/B` Proteus: `RTC_DS = ~(/RD & /WR)`, `RTC_RW = ~DT/R`) |
| `/Y5` | `A8H-AEH` | `U25` | `U22` | `8255A #2` (ctrl `90H`): door switches `PA0-PA2` (`1 = open`), cooling relays `PB0-PB2` (`1 = ON`), per-unit red LEDs `PC0-PC2` |
| `/Y6` | `B0H` | `U27` | `U26` | `ADC0804` for Unit 2 (Fresh Chiller) |
| `/Y7` | `B8H` | `U28` | `U27` | `ADC0804` for Unit 3 (Deep Freezer) |

## Building and Running

### Firmware

Requires MASM 6.14 (`ml.exe`) and 16-bit `link16.exe` in `C:\masm32\bin` or on `PATH`.

```cmd
cmd /c "firmware\Build_Firmware.bat"
```

This builds `firmware\Debug\Debug.exe`, a 16-bit DOS MZ binary loaded directly by Proteus in internal-memory mode. Producing a flat EPROM image with a reset vector at `FFFF0H` is left for physical board bring-up.

### Proteus 9.2 Simulation

Open `proteus/FinalProject.pdsprj` and press Play. The compiled `Debug.exe` is already embedded in the project. If you want to edit and rebuild `main.asm` inside Proteus, run `System -> Compilers Configuration -> Check All` so VSM Studio detects `C:\masm32`.

Simulation details:

- Proteus has no `8284A` model, so the simulation runs the 8086 at `500 kHz` and PIT `CLK2` at `25 kHz` for responsive playback. The target hardware design is `5 MHz` CPU / `2.5 MHz` PCLK from a `15 MHz` crystal.
- The three `ADC0804` devices use `INTCLK = 1` at `64 kHz` in simulation to keep CPU load down.
- `SW_DOOR1..3` are SPST toggle switches feeding `LM393` comparators: closed means door closed (`0`), open means door open (`1`). The `ACK` input on `PA5` uses a momentary pushbutton (`BUTTON`).
- `i8086.DLL` prints a DMA warning in internal-memory mode. You can ignore it since this circuit has no DMA controller.
- On slower PCs, switch `System -> Set Simulator Options -> SPICE Options` to "Default Settings" for extra headroom.

### KiCad 10.0 Schematic

Open `kicad/Silia_8086_ColdStorage.kicad_sch` (Rev `v4.2`) or check the exported PDF `kicad/Silia_8086_ColdStorage.pdf`. ERC (`kicad/erc.rpt`) passes with `0` errors (`49` pre-existing graphical bus-entry warnings on Zone 1-3 bus bars; all nets connect via matching labels).

Rev `v4.2` matches the Proteus circuit: `U22` (`DS12887`) in Motorola mode (`MOT = +5V`) driven by `U29` (`74LS00`), momentary pushbutton `S1` using the `SW_PUSH_H` symbol, `R_FRZ2 = 2.46k`, and an active `5 V DC` (`800 Hz`) buzzer `BZ1`.

KiCad also retains real-PCB additions omitted in Proteus: `+12 V` supply on `U13C`, a `5.6k / 2k` `VREF/2` divider (intended to drive an `LM358` unity-gain buffer on hardware), `1k` LED series resistors, `10k` base pull-downs on `Q1..Q4`, external RC clocks on the ADCs, `MM74C922` timing capacitors and data pull-downs, and tied-off unused logic inputs.

## Controls and Operation

The default PIN is `1234`. A wrong PIN displays `ACCESS DENIED!` for about 1-2 s without blocking alarms or sampling.

Live screen keys:

- `#` cycles line 4 between the RTC time (`HH:MM:SS`) and each unit's `Tmin/Tmax` and accumulated fault time (`MM:SS`, caps at `99:59`).
- `*` opens the PIN prompt for the admin menu.

Admin menu keys:

- `1` views the 12-entry excursion log (`#` steps through records, `*` goes back).
- `2` resets logs, latched alarms, and min/max statistics.
- `3` edits per-unit limits (`1`/`2` adjust `Tlow`, `3`/`4` adjust `Thigh`, `#` saves and moves to the next unit, `*` discards and goes back; valid range is `-55 C` to `+99 C` with `Tlow < Thigh`).
- `*` exits back to the live screen.

Each unit has a `10 s` default grace delay before latching an alarm and logging an excursion. Pressing the momentary `ACK` button (`PA5`, active-low) silences the buzzer while leaving red alarm LEDs lit; the silence latch resets automatically once all alarms clear or another unit latches a new alarm. Both `ACK` and `SW_DOOR1..3` are polled every `40 ms` inside the `IR1` timer ISR (alongside instant `IR2` door interrupts), so quick presses and multi-door openings register right away.

At startup, `rtc_init_cfg` converts any 12-hour or binary RTC time to 24-hour BCD by writing `Reg 0Bh = 82h` before committing the converted time registers, then clears `SET` (`02h`). The 114 bytes of DS12887 NVRAM (`0EH-7FH`) hold:

- `0EH-1FH` (18 bytes): `'S','I'` signature, grace delay, 4-digit ASCII PIN, log ring head/count, and per-unit `Tlow`/`Thigh` limits (bounds-checked on boot; corrupted values restore defaults).
- `20H-7FH` (96 bytes): 12 eight-byte excursion records containing unit ID and cause flags (temperature or door), signed temperature, BCD timestamp (`hr, min, sec, mon, day`), and active grace delay.

`Tmin`, `Tmax`, and fault timers are stored in SRAM and reset on power cycle.

## Version History

- `2026-11-24` (`ceb6845`, `981a44b`) - Initial upload with Round 2 / v2 Case Study and Systems Design documents, early Proteus 9.2 project file, and archived 1-unit schematics.
- `2026-11-24` (`d3c7813`) - Added the first 3-unit KiCad 10.0 schematic (Rev `v4.0`), project symbol library, PDF export, and ERC report.
- `2026-11-26` (`2c8387f`) - Added `firmware/main.asm` with reserved IVT space (`00000H-003FFH`), default handlers for all 256 vectors, ISR `DS` save/restore, keypad buffer guards, and LCD formatting fixes. Expanded the KiCad schematic and updated the Proteus project.
- `2026-11-26` (`cbf1873`) - Added a DS12887 power-on wait and wrapped RTC index/data register accesses in `pushf/cli/popf` so interrupts cannot split a transaction. Updated the KiCad layout and added Proteus components.
- `2026-11-26` (`91887e3`) - Added `Build_Firmware.bat`, prebuilt `Debug.exe`, `proteus/FinalProject.pdf`, and Round 3 / v3 reports. Fixed DS12887 boot time conversion, added ADC startup dummy reads and a 1 Hz ADC watchdog, NVRAM bounds checks, wrapped log-buffer indexing, working-copy limit editing, cooling hysteresis, and Unit 2 `Tlow = +1 C`. Updated KiCad to Rev `v4.1` (`U13C` on `+12 V`, `1k` LED resistors, `10k` transistor pull-downs, and freezer bias updates).
- `2026-11-30` (`879edb1`) - Fixed Proteus real-time performance, DS12887 bus timing, and firmware polling:
  - Rewired Proteus `U31:B` to `DT/R` and removed `U31:C` to fix the 10 ns Motorola RTC bus race that froze the clock and broke NVRAM writes.
  - Tuned simulation clocks (`500 kHz` CPU, `25 kHz` PIT, `64 kHz` ADC) and removed duplicate VSM trace properties.
  - Switched PIT `C0`/`C1` to Mode 3 (`25 Hz` / `40 ms`, software `/25` = exact `1.000 s`) to avoid Proteus Mode 2 drift, and set `C2` to Mode 0 steady-HIGH `OUT2` for the `800 Hz` DC buzzer.
  - Added `40 ms` ISR polling for `ACK` and `SW_DOOR1..3`, atomic `sti; hlt` idle sleep, and fixed `rtc_init_cfg` register write order.
  - Replaced latching `SW1` with a momentary pushbutton, set `R13 = 2.46k`, made VSM Studio paths portable, and trimmed bloated ProPilot XML from the Proteus project file.
- `2026-11-30` (Current, KiCad Rev `v4.2`) - Synced KiCad to match the verified Proteus circuit:
  - Switched `U22` (`DS12887`) to Motorola mode (`MOT = +5V`) using new `U29` (`74LS00`) glue (`RTC_DS`, `RTC_RW`).
  - Added the `SW_PUSH_H` momentary pushbutton symbol for `S1`, updated `R_FRZ2` to `2.46k`, and changed `BZ1` to an active `5 V DC` (`800 Hz`) buzzer.
  - Updated clock labels and schematic notes, verified `0` ERC errors, regenerated `kicad/Silia_8086_ColdStorage.pdf`, refreshed `proteus/FinalProject.pdf`, and rewrote this README with the full version history.
