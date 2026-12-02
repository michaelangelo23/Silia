# Silia - 8086 3-Unit Cold-Storage Temperature Monitor

![Processor](https://img.shields.io/badge/Processor-Intel%208086%20Min%20Mode-0068B5?style=flat-square&logo=intel&logoColor=white)
![Firmware](https://img.shields.io/badge/Firmware-MASM%206.14%20(8086%20ASM)-4A5568?style=flat-square)
![Simulation](https://img.shields.io/badge/Simulation-Proteus%209.2%20VSM-0F766E?style=flat-square)
![Schematic](https://img.shields.io/badge/KiCad-10.0%20Rev%20v4.2-314CB0?style=flat-square&logo=kicad&logoColor=white)
![ERC](https://img.shields.io/badge/KiCad%20ERC-0%20Errors-16A34A?style=flat-square)
[![Release](https://img.shields.io/github/v/tag/michaelangelo23/Silia?label=Release&style=flat-square&color=111827)](https://github.com/michaelangelo23/Silia/releases)
[![MSP Docs](https://img.shields.io/badge/MSP%20Docs-PDF-B91C1C?style=flat-square&logo=adobeacrobatreader&logoColor=white)](msp-submission/MSP.PDF)

Group Silia | USC CpE 3104 - Microprocessors  
Members: Aaron James Monte Siat, Heaven Harley Silay, Mickel Angelo Castroverde  
Instructor: Engr. Marlowe Edgar Burce

## Summary

This is our CpE 3104 microprocessor project built around an Intel 8086 in minimum mode. It monitors three cold-storage units at the same time using LM35 sensors and ADC0804 converters, controls a 12 V cooling relay for each unit, and checks if any door is left open.

Live temperatures, statuses, and stats show up on a 20x4 LCD, while a 3x4 keypad (default PIN `1234`) lets you view logs or change limits. If a temperature goes out of range or a door stays open past the 10 s grace timer, the alarm latches, turns on the red LED and buzzer (which can be muted with the ACK button), and saves a timestamped log to the DS12887 RTC's battery-backed NVRAM (up to 12 records).

Full documentation is in [MSP.PDF](msp-submission/MSP.PDF), the full 8086 assembly listing is in [codelisting.PDF](msp-submission/codelisting.PDF), and the repo layout / version notes are on the [Releases](https://github.com/michaelangelo23/Silia/releases) page.

![System Block Diagram](assets/system_block_diagram.png)

## Cold-Storage Units

Each relay turns ON once temperature hits `Thigh` and turns OFF at `max(Thigh - 2 C, Tlow)` to avoid relay chatter.

| Unit | Type | Default Range | Relay ON / OFF | ADC Port | Proteus / KiCad (ADC) |
| :--- | :--- | :--- | :--- | :--- | :--- |
| Unit 1 | Vaccine Fridge | `+2 C` to `+8 C` | `+8 C` / `+6 C` | `88H` | `U25` / `U11` |
| Unit 2 | Fresh Chiller | `+1 C` to `+4 C` | `+4 C` / `+2 C` | `B0H` | `U26` / `U27` |
| Unit 3 | Deep Freezer | `-20 C` to `0 C` | `0 C` / `-2 C` | `B8H` | `U27` / `U28` |

For Unit 3, two 1N4148 diodes and a `10k / 2.46k` divider shift `VIN-` to `0.987 V` so the LM35 can read down to `-30 C` (`T = ADC - 30` in code). On the KiCad schematic, Unit 3's LM35 (`U13C`) runs on `+12 V` so a real sensor still has enough supply headroom.

## I/O Port Map

A `74LS138` (`U8` in Proteus, `U9` in KiCad) decodes even I/O ports from `80H` to `BFH` (`M/IO = 0`, `A7 = 1`, `A6 = 0`, `A0 = 0`).

| Select | Port | Device | What it handles | Proteus / KiCad |
| :--- | :--- | :--- | :--- | :--- |
| `/Y0` | `80H-86H` | `8255A #1` | Keypad (`PA0-4`), ACK button (`PA5`), 20x4 LCD (`PB`, `PC0-1`), buzzer (`PC3`), status LEDs (`PC4-6`) | `U20` / `U10` |
| `/Y1` | `88H` | `ADC0804` | Unit 1 temperature | `U25` / `U11` |
| `/Y2` | `90H-96H` | `8253A PIT` | 25 Hz (40 ms) system tick to `IR1` and steady-HIGH `OUT2` for the DC buzzer | `U16` / `U14` |
| `/Y3` | `98H-9AH` | `8259A PIC` | Interrupts `IR0` (ADC), `IR1` (timer), `IR2` (doors), `IR3` (keypad) on vectors `20H-23H` | `U17` / `U15` |
| `/Y4` | `A0H-A2H` | `DS12887 RTC` | 24h BCD clock and 114 B NVRAM (Motorola mode: `A0H` index, `A2H` data) | `U13` / `U22` |
| `/Y5` | `A8H-AEH` | `8255A #2` | Door sensors (`PA0-2`), cooling relays (`PB0-2`), per-unit alert LEDs (`PC0-2`) | `U22` / `U25` |
| `/Y6` | `B0H` | `ADC0804` | Unit 2 temperature | `U26` / `U27` |
| `/Y7` | `B8H` | `ADC0804` | Unit 3 temperature | `U27` / `U28` |

## Schematics and Diagrams

### Proteus 9.2 Schematic

[![Proteus 9.2 Schematic](assets/proteus_schematic.png)](proteus/FinalProject.pdf)

### KiCad 10.0 Schematic (Rev v4.2)

[![KiCad 10.0 Schematic Rev v4.2](assets/kicad_schematic_v4.2.png)](kicad/Silia_8086_ColdStorage.pdf)

### LCD Screens and UI State Machine

| 20x4 LCD Screens | UI State Machine |
| :---: | :---: |
| ![20x4 LCD Screens](assets/lcd_ui_screens.png) | ![UI State Machine](assets/ui_state_machine.png) |

### Firmware Data Flow

<p align="center">
  <img src="assets/firmware_data_flow.png" alt="Firmware Data Flow" width="680">
</p>
