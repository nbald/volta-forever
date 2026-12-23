// LEA.HI.SX32 with a uniform source (lea_hi_noimm_sx32__RUR_RUR, issue #40): the high word of a
// 32-bit number, sign extended, shifted left, plus or minus a value that is the same for the warp.
//   toolkits/cuda-12.9.2/bin/nvcc -arch=sm_70 -O3 -cubin -o k_lea.sm70.cubin k_lea.cu
//   toolkits/cuda-13.5.0/bin/nvcc -arch=sm_75 -O3 -cubin -o k_lea.sm75.cubin k_lea.cu
#include <stdint.h>

extern "C" __global__ void k_lea_hi_sx32(int32_t* out, const int32_t* x, int a, int b, int rounds, int n) {
    int i = blockIdx.x * blockDim.x + threadIdx.x;
    if (i >= n) return;
    int v = x[i];
    int acc = 0;
    for (int r = 0; r < rounds; r++) {
        int plus = a * r + b;   // the same for the warp
        int minus = b * r + a;
        acc = acc * 31 + (((v >> 4) + plus) ^ ((v >> 31) + minus) ^ ((v >> 1) - plus));
        v = v * 1664525 + 1013904223;
    }
    out[i] = acc;
}
