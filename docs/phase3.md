# Phase 3 - External Signal Capture

Target board: Terasic DE10-Lite (MAX 10). Language: SystemVerilog.
Status: **Phase 3 complete** (3.1, 3.2a, 3.2b, 3.3 all verified on the board).

---

## 1. Goal

Phase 2 captured an internal pattern (`pattern_lfsr`) into RAM (1 bit x 256 samples). Phase 3 extends it so the probe can:

1. Sample a real input pin (`GPIO_1`) instead of the internal pattern.
2. Verify the capture with on-chip statistics (ones count and transition count).
3. Change the sample rate with switches (1 kHz to 1 MHz).
4. Start the capture from a rising edge on the input pin (edge trigger).

## 2. Signal path

```
GPIO_1 (PIN_W10) -> sync_2ff -> gpio_sync -+-> sample data -> capture_core -> RAM (256 x 1 bit)
                                           |                                      |
                                           +-> rising-edge detector -> trigger    v
                                                                   readback -> ones_counter -> HEX
sample_tick_gen (SW3:SW2) -> sample tick -> capture_core
SW4 selects trigger source: 1 = GPIO rising edge, 0 = keyboard button
```

- `sync_2ff` (ports `async_in`, `sync_out`) is a 2-flip-flop synchronizer. It removes metastability from the asynchronous input.
- The same synchronized signal (`gpio_sync`) feeds both the sample data and the edge detector. Data and trigger therefore always see the same version of the input.
- Each capture stores 256 samples. The sample rate is set by `sample_tick_gen`.

## 3. Files

| File | Purpose |
|---|---|
| `rtl/debug_probe_phase3_top.sv` | Top level for Phase 3. Connects everything below. |
| `rtl/sample_tick_gen.sv` | Generates the sample tick (1 kHz / 10 kHz / 100 kHz / 1 MHz) from SW3:SW2. |
| `rtl/test_wave_gen` | Internal test waveform for the loopback test (3.1). |
| `rtl/ones_counter` | Counts `1` samples and level transitions in the 256 captured samples. |
| `rtl/capture_core`, `capture_controller`, `capture_ram` | Capture engine, state machine (including ARMED), and RAM. |
| `tb_phase3_blocks.sv` | Testbench for the new blocks. |
| `debug_probe_phase1_top.qsf` | Pin assignments (now includes SW2, SW3, SW4). |

> Keep only **one** top-level module in the Quartus project. Having the Phase 2 and Phase 3 tops with the same module name caused a "declared twice" error (fixed).

## 4. Switch and pin map

| Item | Pin | Function |
|---|---|---|
| `GPIO_1` | PIN_W10 | Signal input (from Pi GPIO18 or loopback) |
| `GPIO_3` | PIN_W9 | Internal test wave output (loopback, 3.1 only) |
| SW0, SW1 | - | HEX display select (see section 5) |
| SW2 | PIN_D12 | Sample rate bit 0 |
| SW3 | PIN_C12 | Sample rate bit 1 |
| SW4 | PIN_A12 | Trigger source: 1 = GPIO rising edge, 0 = keyboard button |

All switch pins use 3.3-V LVTTL.

Sample rate select (SW3:SW2):

| SW3:SW2 | Sample rate | Time to capture 256 samples |
|---|---|---|
| 00 | 1 kHz | 256 ms |
| 01 | 10 kHz | 25.6 ms |
| 10 | 100 kHz | 2.56 ms |
| 11 | 1 MHz | 256 us |

## 5. Statistics on HEX

- `SW0 = 1, SW1 = 0`: number of `1` samples (ones count).
- `SW0 = 1, SW1 = 1`: number of transitions (0 to 1 or 1 to 0 between consecutive samples).

Values are 8-bit hex on HEX1:HEX0. A count of 256 does not fit in 8 bits, so it shows as `00` and LEDR1 lights (256 = `0x100`).

## 6. Wiring the Raspberry Pi 4B

| Pi | DE10-Lite |
|---|---|
| GPIO18 (BCM), physical header pin 12, hardware PWM | `GPIO_1` |
| GND | GND (common ground) |

- The Pi outputs 3.3 V logic. **Never feed 5 V into the FPGA pins.**
- Remove the `GPIO_3 -> GPIO_1` jumper before using the Pi.

Pi commands (50% duty):

```
sudo pigpiod
pigs hp 18 <freq_hz> 500000     # start, e.g. pigs hp 18 50 500000
pigs hp 18 0 0                  # stop
```

## 7. How the numbers are predicted

- Half period in samples = (sample rate) / (2 x signal frequency).
- Transitions in 256 samples are about 256 / half period, so 25 or 26 for half period 10.
- With a **rising-edge trigger** the capture starts at the beginning of a high phase, so the result is deterministic. Example at 50 Hz, 1 kHz sample: half period = 10 samples, 13 high blocks and 12 low blocks plus 6 samples, so ones = 130 (`0x82`) and transitions = 25 (`0x19`).
- Example at 10 Hz, 1 kHz sample: half period = 50 samples, so ones = 50 + 50 + 50 = 150 (`0x96`) and transitions = 5.
- With the **keyboard trigger** the start phase is random, so ones and transitions vary by a few counts.

## 8. Phase 3.1 - Internal loopback

`GPIO_3` (PIN_W9) drives the test square wave; a jumper connects it to `GPIO_1` (PIN_W10).

- Simulation (`tb_phase3_blocks.sv`): ones = 128, transitions = 16, `PHASE3 BLOCKS PASSED`.
- Board: ones = `0x80` (128), transitions = `0x10` (16). **PASS**.

Lesson: a bad jumper wire gave random results; replacing it gave stable results. If loopback is unstable, check the wire first.

## 9. Phase 3.2a - External source, fixed 1 kHz

Setup: Pi GPIO18 to `GPIO_1`, common GND, jumper removed. Sample rate 1 kHz, keyboard trigger.

| Frequency | Ones count | Transitions | Expected transitions |
|---|---|---|---|
| 10 Hz | `0x7A` = 122 | `0x05` = 5 | 5 or 6 |
| 50 Hz | `0x82` = 130 | `0x1A` = 26 | 25 or 26 |
| 100 Hz | `0x7F` = 127 | `0x33` = 51 | 51 or 52 |

- Ones count is near 128 for a 50% duty signal. At 10 Hz it depends on the trigger phase, so only transitions are the pass criterion here.
- Verdict: **PASS**. Transitions scale correctly with frequency.
- Limit: at 1 kHz sampling, only signals well below about 250 Hz can be measured meaningfully. This is why 3.2b was needed.

## 10. Phase 3.2b - Selectable sample rate

Each row keeps the signal at 1/20 of the sample rate (half period = 10 samples), so the expected transitions stay 25 or 26. Keyboard trigger.

| SW3:SW2 | Sample rate | Pi signal | Pi command | Ones | Transitions |
|---|---|---|---|---|---|
| 00 | 1 kHz | 50 Hz | `pigs hp 18 50 500000` | `0x82` = 130 | `0x19` = 25 |
| 01 | 10 kHz | 500 Hz | `pigs hp 18 500 500000` | `0x7F` = 127 | `0x19` = 25 |
| 10 | 100 kHz | 5 kHz | `pigs hp 18 5000 500000` | `0x7E` = 126 | `0x19` = 25 |
| 11 | 1 MHz | 50 kHz | `pigs hp 18 50000 500000` | `0x7E` = 126 | `0x19` = 25 |

Verdict: **PASS**. The transition count stays at 25 across a 1000x change of sample rate, so `sample_tick_gen` is correct at every level.

### Aliasing experiment

Sample rate 1 kHz, Pi signal 5 kHz (5 samples per period would be needed, but the sample rate is only 1 kHz, and 5 kHz is an exact multiple of it). Every sample lands on the same phase of the signal.

- HEX shows `00` for both ones and transitions.
- LEDR1 lights, which means ones = 256 (`0x100`) and transitions = 0.

This shows a real limit: a signal above half the sample rate (Nyquist) cannot be captured correctly. The probe shows a constant level instead of the true waveform.

## 11. Phase 3.3 - GPIO rising-edge trigger

Added a trigger-source switch:

- `SW4 = 1`: capture starts on the rising edge of `gpio_sync`.
- `SW4 = 0`: capture starts from the keyboard button (as before).

Implementation notes:

- `GPIO_1` goes through `sync_2ff`, then a rising-edge detector (`gpio_sync` now versus `gpio_sync` one clock earlier).
- A mux selects the edge pulse or the keyboard pulse, based on SW4 (also synchronized).
- The trigger only matters in the ARMED state. With no edge, the state machine stays in ARMED.

### Test results (SW4 = 1)

| Test | Sample rate | Signal | Ones | Transitions | Result |
|---|---|---|---|---|---|
| Normal | 1 kHz | 50 Hz | `0x82` = 130 | `0x19` = 25 | PASS |
| Slow | 1 kHz | 10 Hz | `0x96` = 150 | `0x05` = 5 | PASS (matches the prediction in section 7) |
| Fast | 1 MHz | 50 kHz | `0x82` = 130 | `0x19` = 25 | PASS |
| Repeat | 1 kHz | 50 Hz, several captures | `0x82` each time (at most 1 off) | - | PASS |
| No signal | any | `pigs hp 18 0 0` | stays ARMED, does not go to DONE | - | PASS |

### Regression (SW4 = 0)

Keyboard trigger, 1 MHz, 50 kHz: ones = `0x7E` = 126, transitions = `0x1A` = 26. Same behavior as 3.2b (random phase, transitions 25 or 26). **PASS**.

### Why edge trigger is better

| Trigger | 50 Hz at 1 kHz result | Repeatable? |
|---|---|---|
| Keyboard button | 126 to 130 ones (depends on the phase when pressed) | No |
| GPIO rising edge | 130 ones every time | Yes |

## 12. How to reproduce

1. Compile the project in Quartus and program the board.
2. Connect Pi GPIO18 to `GPIO_1` and the grounds together. Remove the loopback jumper.
3. On the Pi: `sudo pigpiod`, then `pigs hp 18 50 500000`.
4. Set SW3:SW2 = 00 (1 kHz), SW4 = 1.
5. Arm the capture. It should capture and finish by itself.
6. SW0 = 1, SW1 = 0: HEX should show `82`. SW1 = 1: HEX should show `19`.
7. Stop the signal with `pigs hp 18 0 0`, arm again: the board must stay ARMED.

## 13. Troubleshooting

| Symptom | Likely cause |
|---|---|
| Random or unstable results | Loose or bad jumper wire; missing common GND |
| `00` on both displays | Signal too fast for the sample rate (aliasing), or input stuck high (LEDR1 on) |
| Stays ARMED with SW4 = 1 | No rising edge on `GPIO_1`: check the Pi PWM, wiring, SW4 position |
| Results change after the `SW4` switch | Check that SW4 is set before arming |
| "declared twice" error in Quartus | Two top modules with the same name in the project |

## 14. Limits

- Capture depth is 256 samples (1 bit each).
- Maximum useful signal frequency is below half the sample rate; in practice use at most 1/10 of the sample rate for clean counts.
- The capture window depends on the sample rate (256 us to 256 ms).

## 15. Next steps

- Update the main README after Phase 3 is merged.
- Possible extensions: falling-edge and either-edge trigger, pre-trigger buffer, more channels, UART or USB readback of the RAM contents.
