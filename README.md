# 8086 3-Unit Cold-Storage Temperature Monitor

![Processor](https://img.shields.io/badge/Processor-Intel%208086%20Min%20Mode-0068B5?style=flat-square&logo=intel&logoColor=white)
![Firmware](https://img.shields.io/badge/Firmware-MASM%206.14%20(8086%20ASM)-4A5568?style=flat-square)
![Simulation](https://img.shields.io/badge/Simulation-Proteus%209.2%20VSM-0F766E?style=flat-square)
![Schematic](https://img.shields.io/badge/KiCad-10.0%20Rev%20v4.2-314CB0?style=flat-square&logo=kicad&logoColor=white)
![ERC](https://img.shields.io/badge/KiCad%20ERC-0%20Errors-16A34A?style=flat-square)
[![Release](https://img.shields.io/github/v/tag/michaelangelo23/Silia?label=Release&style=flat-square&color=111827)](https://github.com/michaelangelo23/Silia/releases)
[![MSP Docs](https://img.shields.io/badge/MSP%20Docs-PDF-B91C1C?style=flat-square&logo=adobeacrobatreader&logoColor=white)](msp-submission/MSP.PDF)

- Group: Silia (USC CpE 3104 - Microprocessors)
- Members: Aaron James Monte Siat, Heaven Harley Silay, Mickel Angelo Castroverde
- Instructor: Engr. Marlowe Edgar Burce

## Summary

An Intel 8086 minimum-mode monitor that supervises three cold-storage chambers simultaneously with independent thermal bands, optical door supervision, and 12 V cooling relay control. Live unit status, temperature bounds, fault durations, and 12 recent timestamped excursions are displayed on a 20x4 LCD and managed through a 3x4 PIN-protected keypad (`1234` default) backed by a DS12887 RTC and 114 bytes of battery-backed NVRAM.

Key hardware and firmware capabilities:

- **Three-channel sensing and cooling:** Reads `LM35` sensors via three `ADC0804` converters (`1 C` resolution) and switches 12 V cooling relays with a `2 C` hysteresis band (`ON >= Thigh`, `OFF <= max(Thigh - 2 C, Tlow)`).
- **Door and alarm supervision:** Tracks three comparator-buffered door switches (`IR2` + `40 ms` `IR1` polling), enforces a configurable `10 s` default grace period, latches red alert indicators, and lets operators silence the active `5 V DC` buzzer via a momentary `ACK` pushbutton.
- **Persistence and timekeeping:** Runs the `DS12887` RTC in 24-hour BCD Motorola mode (`MOT = +5 V`) using `74LS00` glue logic, storing configuration and a 12-entry circular excursion ring in NVRAM.
- **Verified simulation and PCB schematic:** Pre-configured Proteus 9.2 VSM project (`500 kHz` CPU / `25 kHz` PIT / `64 kHz` internal ADC sim clocks) paired with a compacted KiCad 10.0 Rev `v4.2` schematic (`840 x 482 mm`, `0` ERC errors).

For full theory, design calculations, and test results, see [msp-submission/MSP.PDF](msp-submission/MSP.PDF) and the `2,060`-line assembly listing in [msp-submission/codelisting.PDF](msp-submission/codelisting.PDF). See [GitHub Releases](https://github.com/michaelangelo23/Silia/releases) for the repository layout and release changelog.

![High-Level System Block Diagram](assets/system_block_diagram.png)

## Cold-Storage Units

Each unit operates independently under firmware supervision. Cooling relays activate at or above `Thigh` and deactivate at or below `max(Thigh - 2 C, Tlow)`.

| Unit | Storage Profile | Default Range | Cooling Relay (ON / OFF) | ADC Port |
| :--- | :--- | :--- | :--- | :--- |
| Unit 1 | Vaccine Fridge | `+2 C` to `+8 C` | `>= +8 C` / `<= +6 C` | `88H` |
| Unit 2 | Fresh Chiller | `+1 C` to `+4 C` | `>= +4 C` / `<= +2 C` | `B0H` |
| Unit 3 | Deep Freezer | `-20 C` to `0 C` | `>= 0 C` / `<= -2 C` | `B8H` |

### Sensor and ADC Reference Map

| Unit | Proteus 9.2 (LM35 / ADC) | KiCad Rev v4.2 (LM35 / ADC) |
| :--- | :--- | :--- |
| Unit 1 | `U1 TEMP` / `U25` | `U13A` / `U11` |
| Unit 2 | `U2 TEMP` / `U26` | `U13B` / `U27` |
| Unit 3 | `U3 TEMP` / `U27` | `U13C` / `U28` |

Key front-end notes:

- **Hysteresis and clamping:** Units 1 and 2 clamp readings at `+127 C`. Unit 2 uses `Tlow = +1 C` (above the single-supply LM35 `+2 C` floor) so a drop to `0 C` still triggers a low-temperature alert.
- **Unit 3 negative-temperature offset:** Two `1N4148` diodes lift the LM35 ground through a `4.7k` pull-up while a `10k / 2.46k` divider (`R13` in Proteus, `R_FRZ2` in KiCad) sets `VIN- = 0.987 V`, giving `D = T + 30` across `-30 C` to `+70 C` (`T = min(ADC, 129) - 30`). KiCad powers `U13C` from `+12 V` to preserve `>= 4 V` headroom across the LM35 supply pins.
- **Cross-tool designators:** KiCad reserves `U2` for a real-PCB `8284A` clock generator, shifting several peripheral IC numbers relative to Proteus (`U22` is DS12887 in KiCad vs `8255A #2` in Proteus; `U27` is Unit 2 ADC in KiCad vs Unit 3 ADC in Proteus).

## I/O Port Map

A `74LS138` 3-to-8 decoder (`U8` in Proteus, `U9` in KiCad) maps even isolated I/O addresses `80H-BFH` whenever `M/IO = 0`, `A7 = 1`, `A6 = 0`, and `A0 = 0` (`A5:A3` select `/Y0` through `/Y7`; `A15:A8` are not decoded).

| Select | Port | Device | Function | Ref (Proteus / KiCad) |
| :--- | :--- | :--- | :--- | :--- |
| `/Y0` | `80H-86H` | `8255A #1` | HMI: keypad, `ACK` button, `20x4` LCD, buzzer gate, system LEDs | `U20` / `U10` |
| `/Y1` | `88H` | `ADC0804` | Unit 1 temperature (Vaccine Fridge) | `U25` / `U11` |
| `/Y2` | `90H-96H` | `8253A PIT` | `25 Hz` (`40 ms`) timer tick (`IR1`) and steady-HIGH `OUT2` buzzer gate | `U16` / `U14` |
| `/Y3` | `98H-9AH` | `8259A PIC` | Hardware interrupts `IR0-IR3` (vectors `20H-23H`, specific EOI) | `U17` / `U15` |
| `/Y4` | `A0H-A2H` | `DS12887 RTC` | Clock and `114 B` NVRAM (Motorola mode: `A0H` index, `A2H` data) | `U13` / `U22` |
| `/Y5` | `A8H-AEH` | `8255A #2` | 3-unit I/O: door switches, cooling relays, per-unit LEDs | `U22` / `U25` |
| `/Y6` | `B0H` | `ADC0804` | Unit 2 temperature (Fresh Chiller) | `U26` / `U27` |
| `/Y7` | `B8H` | `ADC0804` | Unit 3 temperature (Deep Freezer) | `U27` / `U28` |

### Port Pinout and Interrupt Quick Reference

| Signal Group | Channel / Pins | Mapping |
| :--- | :--- | :--- |
| `8255A #1` (`80H-86H`, ctrl `90H`) | `PA0-PA5` (In) | Keypad code `PA0-PA3`, keypad `DA` (`PA4`), active-low `ACK` (`PA5`) |
| `8255A #1` (`80H-86H`, ctrl `90H`) | `PB0-PB7`, `PC0-PC6` (Out) | LCD `D0-D7` (`PB`), LCD `RS/E` (`PC0-PC1`), buzzer gate (`PC3`), `OK/WARNING/ALARM` LEDs (`PC4-PC6`) |
| `8255A #2` (`A8H-AEH`, ctrl `90H`) | `PA0-PA2` (In) | Optical door comparator outputs `IR_DOOR1-3` (`1 = open`) |
| `8255A #2` (`A8H-AEH`, ctrl `90H`) | `PB0-PB2`, `PC0-PC2` (Out) | 12 V cooling relays `RL1-RL3` (`PB`, `1 = ON`), per-unit alert LEDs `U1-U3 OPEN` (`PC`) |
| `8259A` (`98H-9AH`, `20H-23H`) | `IR0-IR3` | `IR0` combined ADC EOC, `IR1` `25 Hz` PIT (`40 ms` / `/25 = 1.000 s`), `IR2` ORed doors, `IR3` keypad `DA` |
| `DS12887` Glue (`A0H-A2H`) | `U31` (Prot.) / `U29` (KiCad) | `MOT = +5 V`, `RTC_DS = ~(/RD & /WR)`, `RTC_RW = ~DT/R`, `RTC_AS` on `A0H` write |

## Schematics and Software Diagrams

### Proteus 9.2 Simulation Schematic

[![Proteus 9.2 Simulation Schematic](assets/proteus_schematic.png)](proteus/FinalProject.pdf)

Click the preview above to open the vector PDF ([proteus/FinalProject.pdf](proteus/FinalProject.pdf)).

### KiCad 10.0 Hardware Schematic (Rev v4.2)

[![KiCad 10.0 Hardware Schematic Rev v4.2](assets/kicad_schematic_v4.2.png)](kicad/Silia_8086_ColdStorage.pdf)

Compacted `840 x 482 mm` schematic with `0` ERC errors — click to open the vector PDF ([kicad/Silia_8086_ColdStorage.pdf](kicad/Silia_8086_ColdStorage.pdf)).

### 20x4 LCD Interface and UI State Machine

| 20x4 LM044L LCD Screens | Operator Interface FSM |
| :---: | :---: |
| ![20x4 LM044L LCD Screen Layouts](assets/lcd_ui_screens.png) | ![Operator Interface Finite-State Machine](assets/ui_state_machine.png) |

### Firmware Data Flow

<p align="center">
  <img src="assets/firmware_data_flow.png" alt="Firmware Interrupt and Foreground Data Flow" width="680">
</p>
