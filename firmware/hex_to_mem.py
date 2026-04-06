#!/usr/bin/env python3
"""
Convert objcopy -O verilog output (byte-addressed hex) to
word-addressed hex suitable for $readmemh with a 32-bit wide memory.

Usage: python3 hex_to_mem.py input.hex output.hex

Input format (objcopy -O verilog):
    @00000000
    AB CD EF 01 02 03 ...

Output format ($readmemh compatible, word-addressed, little-endian):
    @00000000
    01EFCDAB
    ...00302
"""

import sys

def convert(infile, outfile):
    data = {}  # byte_addr -> byte_val
    current_addr = 0

    with open(infile, 'r') as f:
        for line in f:
            line = line.strip()
            if not line:
                continue
            if line.startswith('@'):
                current_addr = int(line[1:], 16)
            else:
                for byte_str in line.split():
                    data[current_addr] = int(byte_str, 16)
                    current_addr += 1

    if not data:
        print("Warning: no data found in input file")
        return

    max_addr = max(data.keys())
    # Round up to word boundary
    max_word = (max_addr // 4) + 1

    with open(outfile, 'w') as f:
        last_written = -1
        for word_idx in range(max_word):
            byte_addr = word_idx * 4
            b0 = data.get(byte_addr + 0, 0)
            b1 = data.get(byte_addr + 1, 0)
            b2 = data.get(byte_addr + 2, 0)
            b3 = data.get(byte_addr + 3, 0)
            # Little-endian: byte 0 is LSB
            word = (b3 << 24) | (b2 << 16) | (b1 << 8) | b0
            if word != 0 or word_idx == 0:
                if word_idx != last_written + 1:
                    f.write(f"@{word_idx:08X}\n")
                f.write(f"{word:08X}\n")
                last_written = word_idx

    print(f"Converted {len(data)} bytes -> {max_word} words")
    print(f"Output: {outfile}")

if __name__ == '__main__':
    if len(sys.argv) != 3:
        print(f"Usage: {sys.argv[0]} input.hex output.hex")
        sys.exit(1)
    convert(sys.argv[1], sys.argv[2])
