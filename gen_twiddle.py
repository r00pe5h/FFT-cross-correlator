import math
import struct

N, HALF = 256, 128

def f32(x):
    return struct.unpack('<I', struct.pack('<f', x))[0]

with open("twiddle_rom.mem", "w") as f:
    for k in range(HALF):
        a = -2 * math.pi * k / N
        cos_bits = f32(math.cos(a))
        sin_bits = f32(math.sin(a))
        f.write(f"{cos_bits:08x}\n")
        f.write(f"{sin_bits:08x}\n")
