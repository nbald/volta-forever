# The part of the library shared by all jumps: binding a function on its first call.
#
# Every function jumps through a slot that starts empty (.bss). The first call finds the slot empty,
# arrives here with the slot's number, and gets the address from vf_fwd_resolve (dlsym on the
# target CUDA 12 library, loaded on the first call of any function). The registers that carry
# arguments are kept, so the function is then entered as if it had been called directly: a jump,
# not a call, so that arguments on the stack, structures by value and variable argument lists pass
# unchanged.

#if defined(__aarch64__)

    .hidden vf_fwd_bind
    .type vf_fwd_bind,@function
vf_fwd_bind:
    sub sp, sp, #208
    stp x0, x1, [sp, #0]
    stp x2, x3, [sp, #16]
    stp x4, x5, [sp, #32]
    stp x6, x7, [sp, #48]
    stp x8, x30, [sp, #64]
    stp q0, q1, [sp, #80]
    stp q2, q3, [sp, #112]
    stp q4, q5, [sp, #144]
    stp q6, q7, [sp, #176]
    mov x0, x16
    bl vf_fwd_resolve
    mov x17, x0
    ldp q6, q7, [sp, #176]
    ldp q4, q5, [sp, #144]
    ldp q2, q3, [sp, #112]
    ldp q0, q1, [sp, #80]
    ldp x8, x30, [sp, #64]
    ldp x6, x7, [sp, #48]
    ldp x4, x5, [sp, #32]
    ldp x2, x3, [sp, #16]
    ldp x0, x1, [sp, #0]
    add sp, sp, #208
    ret
    .size vf_fwd_bind,.-vf_fwd_bind

    .hidden vf_fwd_slow
    .type vf_fwd_slow,@function
vf_fwd_slow:
    stp x29, x30, [sp, #-16]!
    bl vf_fwd_bind
    ldp x29, x30, [sp], #16
    br x17
    .size vf_fwd_slow,.-vf_fwd_slow

    .hidden vf_fwd_status_entry
    .type vf_fwd_status_entry,@function
vf_fwd_status_entry:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x17
    adrp x9, vf_slots
    add x9, x9, :lo12:vf_slots
    ldr x20, [x9, x16, lsl #3]
    cbnz x20, 1f
    bl vf_fwd_bind
    mov x20, x17
1:  sub sp, sp, x19, lsl #3
    mov x9, #0
2:  cmp x9, x19
    b.hs 3f
    add x10, x29, #32
    ldr x11, [x10, x9, lsl #3]
    str x11, [sp, x9, lsl #3]
    add x9, x9, #1
    b 2b
3:  blr x20
    bl vf_fwd_xlat
    mov sp, x29
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
    .size vf_fwd_status_entry,.-vf_fwd_status_entry
    .hidden vf_fwd_xlat

#else

# On entry r11 = slot number, rsp % 16 == 8 (after a call). Returns the function's address in r11 and
# keeps every register that carries an argument, and r10.
    .hidden vf_fwd_bind
    .type vf_fwd_bind,@function
vf_fwd_bind:
    sub $200,%rsp
    mov %rdi,0(%rsp)
    mov %rsi,8(%rsp)
    mov %rdx,16(%rsp)
    mov %rcx,24(%rsp)
    mov %r8,32(%rsp)
    mov %r9,40(%rsp)
    mov %rax,48(%rsp)
    mov %r10,56(%rsp)
    movdqu %xmm0,64(%rsp)
    movdqu %xmm1,80(%rsp)
    movdqu %xmm2,96(%rsp)
    movdqu %xmm3,112(%rsp)
    movdqu %xmm4,128(%rsp)
    movdqu %xmm5,144(%rsp)
    movdqu %xmm6,160(%rsp)
    movdqu %xmm7,176(%rsp)
    mov %r11,%rdi
    call vf_fwd_resolve
    mov %rax,%r11
    mov 0(%rsp),%rdi
    mov 8(%rsp),%rsi
    mov 16(%rsp),%rdx
    mov 24(%rsp),%rcx
    mov 32(%rsp),%r8
    mov 40(%rsp),%r9
    mov 48(%rsp),%rax
    mov 56(%rsp),%r10
    movdqu 64(%rsp),%xmm0
    movdqu 80(%rsp),%xmm1
    movdqu 96(%rsp),%xmm2
    movdqu 112(%rsp),%xmm3
    movdqu 128(%rsp),%xmm4
    movdqu 144(%rsp),%xmm5
    movdqu 160(%rsp),%xmm6
    movdqu 176(%rsp),%xmm7
    add $200,%rsp
    ret
    .size vf_fwd_bind,.-vf_fwd_bind

# Slow path of a plain jump, entered by a jump from the function's first instructions.
    .hidden vf_fwd_slow
    .type vf_fwd_slow,@function
vf_fwd_slow:
    sub $8,%rsp
    call vf_fwd_bind
    add $8,%rsp
    jmp *%r11
    .size vf_fwd_slow,.-vf_fwd_slow

# Functions whose returned status is renumbered (12.9's values to 13.5's). r11 = slot number, r10 =
# number of stack words to copy (even). Calls the 12.9 function with a copy of the caller's stack
# arguments (more words than it has is harmless: they are read, never written), then renumbers eax.
    .hidden vf_fwd_status_entry
    .type vf_fwd_status_entry,@function
vf_fwd_status_entry:
    push %rbp
    mov %rsp,%rbp
    push %rbx
    sub $8,%rsp
    lea vf_slots(%rip),%rax
    mov (%rax,%r11,8),%rax
    test %rax,%rax
    jnz 1f
    call vf_fwd_bind
    mov %r11,%rax
1:  mov %rax,%r11
    mov %r10,%rbx
    lea (,%rbx,8),%rax
    sub %rax,%rsp
    xor %eax,%eax
2:  cmp %rbx,%rax
    jae 3f
    mov 16(%rbp,%rax,8),%r10
    mov %r10,(%rsp,%rax,8)
    inc %rax
    jmp 2b
3:  call *%r11
    mov %eax,%edi
    call vf_fwd_xlat
    mov -8(%rbp),%rbx
    leave
    ret
    .size vf_fwd_status_entry,.-vf_fwd_status_entry
    .hidden vf_fwd_xlat

#endif
