import math
import struct

N, HALF = 256, 128

def f32(x):
    # IEEE-754 single precision, matching the fp_mult/fp_addsub IP's
    # A_Precision_Type=Single format -- pack as raw 32-bit hex.
    return struct.unpack('<I', struct.pack('<f', x))[0]

with open("twiddle_rom.mem", "w") as f:
    for k in range(HALF):
        a = -2 * math.pi * k / N
        cos_bits = f32(math.cos(a))
        sin_bits = f32(math.sin(a))
        # Two separate 32-bit float words per angle (cos then sin) --
        # was one packed 32-bit Q1.15 word before; now each twiddle
        # component needs its own full 32-bit float word, so
        # twiddle_rom.v's read logic and word count need updating to
        # match (2 words per k instead of 1 -- see twiddle_rom.v notes).
        f.write(f"{cos_bits:08x}\n")
        f.write(f"{sin_bits:08x}\n")
