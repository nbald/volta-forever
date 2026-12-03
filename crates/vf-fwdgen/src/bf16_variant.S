# The bf16 variant: binding an intercepted function on its first call, as vf_fwd_bind does for a
# forwarded one; every register that carries an argument is kept.

#if defined(__aarch64__)

    .hidden vf_icpt_bind
    .type vf_icpt_bind,@function
vf_icpt_bind:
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
    bl vf_icpt_resolve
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
    .size vf_icpt_bind,.-vf_icpt_bind

    .hidden vf_icpt_slow
    .type vf_icpt_slow,@function
vf_icpt_slow:
    stp x29, x30, [sp, #-16]!
    bl vf_icpt_bind
    ldp x29, x30, [sp], #16
    br x17
    .size vf_icpt_slow,.-vf_icpt_slow
    .hidden vf_icpt_resolve

#else

    .hidden vf_icpt_bind
    .type vf_icpt_bind,@function
vf_icpt_bind:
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
    call vf_icpt_resolve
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
    .size vf_icpt_bind,.-vf_icpt_bind

    .hidden vf_icpt_slow
    .type vf_icpt_slow,@function
vf_icpt_slow:
    sub $8,%rsp
    call vf_icpt_bind
    add $8,%rsp
    jmp *%r11
    .size vf_icpt_slow,.-vf_icpt_slow
    .hidden vf_icpt_resolve

#endif
