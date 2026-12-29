# Calibration

The core works on **counts**, the averaged 12-bit ADC reading. The calibration constants are parameters of `rtl/water_quality_core.v`.

With the 2:3 divider and a 3.3 V ADC reference:

```
counts = V_sensor * (2/3) / 3.3 * 4096 = V_sensor * 827.5
```

The 3.3 V supply is also the ADC reference, so its error goes straight into the pH reading. Measuring counts with buffer solutions, as below, cancels a constant error.

## pH: two buffer solutions

1. Put the probe in pH 7 buffer, wait until the reading settles and note the counts, `n7`.
2. Rinse the probe and repeat with pH 4 buffer to get `n4`.
3. Calculate:

```
slope = (400 - 700) / (n4 - n7)          hundredths of pH per count
PH_B  = round(slope * 65536)
PH_C  = round((700 - slope * n7) * 65536)
```

To find the counts from the displayed pH, turn the current constants around: `counts = (pH*100*65536 - PH_C) / PH_B`.

The defaults assume 2.5 V at pH 7 and 0.18 V less for each pH step up. They give `slope = -0.6714`, `PH_B = -44000` and `PH_C = 136897422`.

## Turbidity: a quadratic

The defaults use a curve that is widely used with the DFRobot SEN0189 sensor on a 5 V supply:

```
NTU = -1120.4 V^2 + 5742.3 V - 4352.9
```

It is only meaningful from about 2.56 V, where it peaks near 3000 NTU, up to 4.2 V in clear water. Lower voltages are shown as 3000 NTU.

For a curve `NTU = a V^2 + b V + c` and `k = 827.5` counts per volt:

```
TURB_A = round(a / k^2 * 2^24)
TURB_B = round(b / k * 2^24)
TURB_C = round(c * 2^24)
```

These sensors vary a lot. At least note the voltage in clear water, and shift `c` so that it reads zero there.

## Check the new values

`make scale_calib` compares the constants with the formulas for every ADC code. Update the two formulas in `sim/tb_scale_calib.v` to match your calibration, and the test will find arithmetic mistakes.
