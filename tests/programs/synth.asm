; SYNTH.COM - choose the mt32-pi engine with its custom SysEx F0 7D 03 xx F7 (MPU-401 at 330h).
;
;   SYNTH MUNT     xx = 00  Munt (MT-32)
;   SYNTH FLUID    xx = 01  FluidSynth (SoundFonts)
;   SYNTH SC55     xx = 02  Nuked-SC55 (Sound Canvas)
;   SYNTH NUKED    xx = 03  Nuked-MT32
;   (or a digit 0-3; only the first letter counts)
;
; The engine stays until the MiSTer menu's synth setting changes or the core is reloaded.
; nasm -f bin synth.asm -o SYNTH.COM
;
; Copyright (c) 2026, z486_MiSTer native VGA fork. BSD 2-Clause licence: see LICENSE.txt in this folder.

        org     100h

MPU_DATA equ    330h
MPU_STAT equ    331h

start:  mov     si, 81h
.skip:  lodsb
        cmp     al, ' '
        je      .skip
        cmp     al, 13
        je      usage
        and     al, 0DFh                ; upper case (digits stay digits after the check below)
        mov     bx, names
        xor     cx, cx
.find:  cmp     al, [bx]
        je      .found
        add     bx, 16
        inc     cx
        cmp     cx, 4
        jb      .find
        mov     al, [si-1]              ; a digit 0-3
        sub     al, '0'
        cmp     al, 3
        ja      usage
        mov     cl, al
        mov     bx, names
        mov     ah, 16
        mul     ah
        add     bx, ax
.found: mov     [engine], cl
        ; UART mode (3Fh) and swallow the acknowledge, if any
        mov     dx, MPU_STAT
        call    waitw
        mov     al, 3Fh
        out     dx, al
        mov     cx, 2000
.ack:   in      al, dx
        test    al, 80h                 ; bit 7 clear = a byte to read
        jz      .rd
        loop    .ack
        jmp     .send
.rd:    mov     dx, MPU_DATA
        in      al, dx
.send:  mov     si, sysex
        mov     al, [engine]
        mov     [sysex+3], al
        mov     cx, 5
.byte:  mov     dx, MPU_STAT
        call    waitw
        lodsb
        mov     dx, MPU_DATA
        out     dx, al
        loop    .byte
        mov     dx, m_sent
        mov     ah, 9
        int     21h
        lea     dx, [bx+1]
        mov     ah, 9
        int     21h
        mov     dx, m_tail
        mov     ah, 9
        int     21h
        mov     al, [engine]
        add     al, '0'
        mov     dl, al
        mov     ah, 2
        int     21h
        mov     dx, m_end
        mov     ah, 9
        int     21h
        int     20h

; wait until the MPU can take a byte (status bit 6 clear), with a time limit
waitw:  push    cx
        mov     cx, 0FFFFh
.w:     in      al, dx
        test    al, 40h
        jz      .ok
        loop    .w
.ok:    pop     cx
        ret

usage:  mov     dx, m_usage
        mov     ah, 9
        int     21h
        int     20h

engine  db      0
sysex   db      0F0h, 7Dh, 03h, 00h, 0F7h
names:                                  ; 16 bytes each: key letter, name, '$'
e0      db      'M', 'Munt (MT-32)$'
        times   16-($-e0) db 0
e1      db      'F', 'FluidSynth$'
        times   16-($-e1) db 0
e2      db      'S', 'Nuked-SC55$'
        times   16-($-e2) db 0
e3      db      'N', 'Nuked-MT32$'
        times   16-($-e3) db 0
m_sent  db      'mt32-pi engine: $'
m_tail  db      ' (SysEx F0 7D 03 0$'
m_end   db      ' F7 sent)', 13, 10, '$'
m_usage db      'SYNTH MUNT | FLUID | SC55 | NUKED   (or 0-3): choose the mt32-pi engine', 13, 10
        db      'with the custom SysEx F0 7D 03 xx F7 through the MPU-401 at 330h.', 13, 10, '$'
