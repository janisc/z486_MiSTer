; DOTSTAT.COM - read the dot-clock PLL status of this fork (z486nv, release 14 and later; port 2D8h)
;   bit 0 PLL locked, bit 1 the enable follows the PLL (settled on the wanted family),
;   bits 4:2 family the PLL is programmed for (0 25.175, 1 28.322, 2 32.5, 3 35.9, 4 65 MHz, 5 24bpp),
;   bit 5 the VGA block's enable is slaved right now, bit 6 reprogramming in progress,
;   bit 7 the output stage runs (step 2 builds); port 2D9h = the output stage's re-centring count;
;   ports 2DAh-2DDh = the PLL's C0 register read back over DPRIO at address 00h (lo, hi) and 11h (lo, hi)
;   after the last reprogramming (1212 = divide by 36, 1010 = by 32, 0D0D = by 26, 0707 = by 14, 0606 = by 12).
;   DOTSTAT [n]: print n readings a frame apart (default 1), e.g. DOTSTAT 70 to watch a mode switch.
; nasm -f bin dotstat.asm -o DOTSTAT.COM
;
; Copyright (c) 2026, z486_MiSTer native VGA fork. BSD 2-Clause licence: see LICENSE.txt in this folder.

        cpu     8086
        org     100h

start:  mov     si, 81h
.skip:  lodsb
        cmp     al, ' '
        je      .skip
        mov     cx, 1
        cmp     al, 13
        je      .go
        xor     cx, cx                  ; parse a decimal count
.dig:   sub     al, '0'
        cmp     al, 9
        ja      .go
        xor     ah, ah
        xchg    ax, cx
        mov     dx, 10
        mul     dx
        add     cx, ax
        lodsb
        jmp     .dig
.go:    jcxz    .one
        jmp     .loop
.one:   mov     cx, 1
.loop:  push    cx
        mov     dx, 2D8h
        in      al, dx
        mov     bl, al
        mov     dx, m_port
        call    puts
        mov     al, bl
        call    puthex
        mov     dx, m_lock
        test    bl, 1
        jnz     .l1
        mov     dx, m_nolock
.l1:    call    puts
        mov     dx, m_slaved
        test    bl, 2
        jnz     .s1
        mov     dx, m_frac
.s1:    call    puts
        mov     dx, m_fam
        call    puts
        mov     al, bl
        shr     al, 1
        shr     al, 1
        and     al, 7
        add     al, '0'
        call    putc
        mov     dx, m_busy
        test    bl, 40h
        jnz     .b1
        mov     dx, m_nobusy
.b1:    call    puts
        mov     dx, m_out
        test    bl, 80h
        jnz     .o1
        mov     dx, m_noout
.o1:    call    puts
        mov     dx, 2D9h
        in      al, dx
        call    puthex
        mov     dx, m_c0a
        call    puts
        mov     dx, 2DBh
        in      al, dx
        call    puthex
        mov     dx, 2DAh
        in      al, dx
        call    puthex
        mov     dx, m_c0b
        call    puts
        mov     dx, 2DDh
        in      al, dx
        call    puthex
        mov     dx, 2DCh
        in      al, dx
        call    puthex
        mov     dx, m_crlf
        call    puts
        call    waitvs                  ; one frame between readings
        pop     cx
        dec     cx
        jz      .done
        jmp     .loop
.done:  int     20h

waitvs: mov     dx, 3DAh
.a:     in      al, dx
        test    al, 8
        jnz     .a
.b:     in      al, dx
        test    al, 8
        jz      .b
        ret

puthex: push    ax
        shr     al, 1
        shr     al, 1
        shr     al, 1
        shr     al, 1
        call    .nib
        pop     ax
.nib:   and     al, 0Fh
        add     al, '0'
        cmp     al, '9'
        jbe     putc
        add     al, 7
putc:   mov     dl, al
        mov     ah, 2
        int     21h
        ret
puts:   mov     ah, 9
        int     21h
        ret

m_port   db 'dot-clock status 2D8h = $'
m_c0a    db ', C0 at 00h $'
m_c0b    db ' at 11h $'
m_lock   db '  PLL locked$'
m_nolock db '  PLL NOT locked$'
m_slaved db ', enable follows PLL$'
m_frac   db ', enable from the 85 MHz divider$'
m_fam    db ', family $'
m_busy   db ', reprogramming$'
m_nobusy db '$'
m_out    db ', output stage running, resyncs $'
m_noout  db ', output stage off/old build, 2D9h $'
m_crlf   db 13, 10, '$'
