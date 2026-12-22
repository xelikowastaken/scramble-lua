# A-10C calibrated store coordinates

These coordinates are the fixed baseline for later weapon work. Do not move an
existing store to compensate for a different model; adjust only that new
store's wrapper XML.

- AIM-9 mounted model: `attachments/aim9/aim9_1_0.xml`
  - instance Y: `0.65`
  - joint Y: `0.85`
- MK-82 left pylon 5: `0.75 -0.20 0.05`
- MK-82 right pylon 6: `-0.85 -0.20 0.05`
- MK-82 wrapper: `attachments/mk82/mk82_1_0.xml`
  - store instance: `0.20 0.25 0.20`
  - release joint: `0.20 0.40 0.20`
- AGM-65 left pylon 7: `-0.90 -0.10 0.05`
- AGM-65 right pylon 8: `0.80 -0.10 0.05`
- AGM-65 wrapper: `attachments/agm65/agm65_1_0.xml`
  - mounted instance: `0.00 -0.22 0.00` (unchanged)
  - central joint: `0.00 -0.02 0.00` (AIM-9 method, +20 cm above store)
- GBU-12 left inboard pylon 9: `2.90 -1.00 0.05`
  - authored LEFT_WING bounds: X `66..67`, Y `71..88`, Z `18..22`
  - release light world lateral position: `-1.35 m`
- GBU-12 right inboard pylon 10: `-3.00 -1.00 0.05`
  - exact authored RIGHT_WING mirror bounds: X `95..96`
  - release light world lateral position: `+1.35 m`
- GBU-12 wrapper: `attachments/gbu12/gbu12_1_0.xml`
  - mounted instance: `0.00 -0.22 0.00`
  - central joint: `0.00 -0.02 0.00`
