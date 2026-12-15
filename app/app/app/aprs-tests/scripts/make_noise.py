#!/usr/bin/env python3
"""Writes 30 minutes of white noise at 16 kHz, to test for false decodes.  make_noise.py [out.wav]"""
import numpy as np, sys, wave
out = sys.argv[1] if len(sys.argv) > 1 else 'noise30.wav'
rng = np.random.default_rng(1); fs = 16000
x = (rng.standard_normal(fs * 60 * 30) * 6000).clip(-32767, 32767).astype('<i2')
w = wave.open(out, 'wb'); w.setnchannels(1); w.setsampwidth(2); w.setframerate(fs)
w.writeframes(x.tobytes()); w.close()
