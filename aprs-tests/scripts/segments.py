# The ten packets of the 15 December 2026 recording: end of frame (s) and frame duration (s).
PACKETS = [(23.46, 0.44), (40.57, 0.49), (82.14, 0.21), (307.66, 0.21), (376.40, 0.60),
           (397.15, 1.03), (402.71, 0.84), (428.53, 0.36), (446.73, 0.70), (474.92, 0.21)]
BEFORE, AFTER = 1.5, 0.5     # seconds kept before the frame starts and after it ends
# When each station's carrier was present, from the drop in open-squelch noise (4 to 7 kHz, 50 ms
# blocks, more than 1 dB below the noise alone): start relative to the start of the frame, and
# end relative to its end, in seconds.
CARRIERS = [(-0.95, 0.11), (-0.90, 0.11), (-0.85, 0.09), (-0.95, 0.04), (-1.00, 0.10),
            (-0.95, 0.17), (-0.95, 0.16), (-0.80, 0.04), (-1.05, 0.10), (-0.85, 0.09)]
