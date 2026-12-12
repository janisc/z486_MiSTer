; MIXFULL.COM - set the SB16 mixer (220h) to full volume: master, voice, MIDI, CD, line = 31 (0 dB)
;
; Copyright (c) 2026, z486_MiSTer native VGA fork. BSD 2-Clause licence: see LICENSE.txt in this folder.
        org     100h
        mov     si, regs
.next:  lodsb
        or      al, al
        jz      .done
        mov     dx, 224h
        out     dx, al
        mov     al, 0F8h            ; 31 << 3
        inc     dx
        out     dx, al
        jmp     .next
.done:  mov     dx, msg
        mov     ah, 9
        int     21h
        int     20h
regs    db 30h, 31h, 32h, 33h, 34h, 35h, 36h, 37h, 38h, 39h, 0
msg     db 'SB16 mixer: master, voice, MIDI, CD and line at full volume (0 dB).', 13, 10, '$'
