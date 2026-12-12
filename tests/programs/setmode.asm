; SETMODE.COM <hexmode> - set a video mode through VBE 4F02 (standard numbers below 100h
; work too) and hold it until a key is pressed, then return to text mode and print
; the 4F02 result. For looking at a mode's raster on the monitor.
; nasm -f bin setmode.asm -o SETMODE.COM
;
; Copyright (c) 2026, z486_MiSTer native VGA fork. BSD 2-Clause licence: see LICENSE.txt in this folder.
        org 100h
        cpu 386
start:
        mov     si, 81h
.skip:  lodsb
        cmp     al, ' '
        je      .skip
        xor     bx, bx
.hex:   cmp     al, 0Dh
        je      .got
        cmp     al, ' '
        je      .got
        sub     al, '0'
        cmp     al, 9
        jbe     .d
        and     al, 0DFh
        sub     al, 7
.d:     shl     bx, 4
        or      bl, al
        lodsb
        jmp     .hex
.got:   mov     [mode], bx
        mov     ax, 4F02h
        int     10h
        mov     [res], ax
        ; optional second argument '6': replay VBETEST's 4F06 BL=0 (scan line length = xres from 4F01)
        push    si
.arg2:  lodsb
        cmp     al, ' '
        je      .arg2
        cmp     al, '6'
        jne     .noset
        mov     ax, 4F01h
        mov     cx, [mode]
        and     cx, 3FFFh
        mov     di, info
        int     10h
        mov     ax, 4F06h
        xor     bl, bl
        mov     cx, [info+18]
        int     10h
.noset: pop     si
        ; fill the first 64 KB of the frame buffer so the raster is lit whatever the mode
        push    es
        mov     ax, 0A000h
        mov     es, ax
        xor     di, di
        mov     ax, 0AAAAh
        mov     cx, 8000h
        rep     stosw
        pop     es
        ; and a line of text through the BIOS (works in every mode)
        mov     si, banner
.tty:   lodsb
        or      al, al
        jz      .wait
        mov     ah, 0Eh
        mov     bx, 000Fh
        int     10h
        jmp     .tty
.wait:  mov     ah, 0                   ; wait for a key
        int     16h
        mov     ax, 0003h
        int     10h
        mov     dx, msg
        mov     ah, 9
        int     21h
        mov     ax, [res]
        call    hex16
        mov     ax, 4C00h
        int     21h
hex16:  push    ax
        mov     al, ah
        call    hex8
        pop     ax
hex8:   push    ax
        shr     al, 4
        call    nib
        pop     ax
nib:    push    dx
        and     al, 0Fh
        add     al, '0'
        cmp     al, '9'
        jbe     .p
        add     al, 7
.p:     mov     dl, al
        mov     ah, 2
        int     21h
        pop     dx
        ret
msg     db 'SETMODE: 4F02=$'
banner  db 'SETMODE holding the mode, press a key', 0
res     dw 0
mode    dw 0
info    times 256 db 0
