; SMCTEST.COM - self-modifying code the way Borland's 8087 glue does it: INT 34h..3Dh
; placeholders rewritten into x87 opcodes right before they execute. Each step prints
; before the next; EMM386's CS:IP (if it halts) maps onto smctest.lst (IP = 0x100 + offset).
;
; Copyright (c) 2026, z486_MiSTer native VGA fork. BSD 2-Clause licence: see LICENSE.txt in this folder.
        org 100h
start:  mov     dx, m_start
        call    print
; A: patch the very next instruction (INT 3 -> NOP), then execute it
        mov     byte [tA], 90h
tA:     int     3
        mov     dx, m_a
        call    print
; B: patch the next instruction with two bytes: INT 34h -> FNOP (D9 D0)
        mov     word [tB], 0D0D9h
tB:     int     34h
        mov     dx, m_b
        call    print
; C: Borland style: an INT 34h handler patches the call site into FNOP and re-executes it
        push    es
        xor     ax, ax
        mov     es, ax
        mov     word [es:34h*4], h34
        mov     word [es:34h*4+2], cs
        pop     es
tC:     int     34h                     ; becomes FNOP, executed again after the IRET
        mov     dx, m_c
        call    print
; D: same, with a real x87 instruction pair: INT 35h -> FLD1 (D9 E8), then FSTP
        push    es
        xor     ax, ax
        mov     es, ax
        mov     word [es:35h*4], h35
        mov     word [es:35h*4+2], cs
        pop     es
tD:     int     35h                     ; becomes FLD1
        fstp    qword [tmp]
        mov     dx, m_d
        call    print
; E: patch 32 bytes ahead (beyond a prefetch line), then run into it
        mov     word [tE], 0D0D9h
        times 32 nop
tE:     int     34h                     ; already FNOP by the time it is reached
        mov     dx, m_e
        call    print
        int     20h

h34:    push    bp                      ; handler: stack = ip, cs, flags
        mov     bp, sp
        push    bx
        mov     bx, [bp+2]              ; return ip = after the 2-byte INT
        sub     bx, 2
        mov     word [cs:bx], 0D0D9h    ; FNOP
        mov     [bp+2], bx              ; re-execute at the patched site
        pop     bx
        pop     bp
        iret
h35:    push    bp
        mov     bp, sp
        push    bx
        mov     bx, [bp+2]
        sub     bx, 2
        mov     word [cs:bx], 0E8D9h    ; FLD1
        mov     [bp+2], bx
        pop     bx
        pop     bp
        iret

print:  mov     ah, 9
        int     21h
        ret

m_start db 'SMCTEST: start', 13, 10, '$'
m_a     db 'A next-byte patch ok', 13, 10, '$'
m_b     db 'B next-word patch INT34h->FNOP ok', 13, 10, '$'
m_c     db 'C handler patch INT34h->FNOP ok', 13, 10, '$'
m_d     db 'D handler patch INT35h->FLD1 ok', 13, 10, '$'
m_e     db 'E patch 32 bytes ahead ok', 13, 10, '$'
tmp     dq 0
