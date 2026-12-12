; MODEDUMP.COM <hexmode> - set a VBE mode and dump what the BIOS and the CRTC say about it.
;   4F01 mode info: bytes per scanline, x, y, bpp, pages; 4F06 BL=1 scanline length;
;   CRTC 00-18h and 30h-37h, SEQ 00-07, ATC 10/13/16, GR 05/06, pel mask (3C6).
; Prints everything after returning to text mode.
; nasm -f bin modedump.asm -o MODEDUMP.COM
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
        test    bx, bx
        jnz     .have
        ; no mode / 0: print the VBE mode list (4F00 info block, mode pointer at +14)
        mov     ax, 4F00h
        mov     di, info
        int     10h
        push    ds
        lds     si, [info+14]
.lst:   lodsw
        cmp     ax, 0FFFFh
        je      .lend
        call    hex16
        push    ds
        push    cs
        pop     ds
        call    spc
        pop     ds
        jmp     .lst
.lend:  pop     ds
        call    crlf
        mov     ax, 4C00h
        int     21h
.have:
        ; 4F01 mode info (without the mode-set flag bits 14/15)
        mov     ax, 4F01h
        mov     cx, bx
        and     cx, 3FFFh
        mov     di, info
        int     10h
        mov     [r4f01], ax
        ; 4F02 set mode
        mov     ax, 4F02h
        mov     bx, [mode]
        int     10h
        mov     [r4f02], ax
        ; optional: '6' after the mode = replay VBETEST's 4F06 BL=0 (set scan line length = xres)
        push    si
.arg2:  lodsb
        cmp     al, ' '
        je      .arg2
        cmp     al, '6'
        jne     .noset
        mov     ax, 4F06h
        xor     bl, bl
        mov     cx, [info+18]
        int     10h
.noset: pop     si
        ; 4F06 BL=1 get scanline length
        mov     ax, 4F06h
        mov     bl, 1
        int     10h
        mov     [r4f06], ax
        mov     [sl_bytes], bx
        mov     [sl_pix], cx
        mov     [sl_max], dx
        ; 4F07 set display start x=0, y=YRes (page 1): CRTC 0C/0D/33 in the dump show the result
        mov     ax, 4F07h
        xor     bx, bx
        xor     cx, cx
        mov     dx, [info+20]
        int     10h
        mov     [r4f07], ax
        ; CRTC 00-18h
        mov     di, crtc
        xor     cl, cl
.c1:    mov     dx, 3D4h
        mov     al, cl
        out     dx, al
        inc     dx
        in      al, dx
        stosb
        inc     cl
        cmp     cl, 19h
        jb      .c1
        ; CRTC 30-37h
        mov     cl, 30h
.c2:    mov     dx, 3D4h
        mov     al, cl
        out     dx, al
        inc     dx
        in      al, dx
        stosb
        inc     cl
        cmp     cl, 38h
        jb      .c2
        ; CRTC 3F (ET4000: bit 0 = horizontal total bit 8, bit 7 = offset bit 8)
        mov     dx, 3D4h
        mov     al, 3Fh
        out     dx, al
        inc     dx
        in      al, dx
        mov     [r3f], al
        ; SEQ 00-07
        xor     cl, cl
.s1:    mov     dx, 3C4h
        mov     al, cl
        out     dx, al
        inc     dx
        in      al, dx
        stosb
        inc     cl
        cmp     cl, 8
        jb      .s1
        ; ATC 10h, 13h, 16h
        mov     cl, 10h
        call    atc
        mov     cl, 13h
        call    atc
        mov     cl, 16h
        call    atc
        ; GR 05, 06
        mov     dx, 3CEh
        mov     al, 5
        out     dx, al
        inc     dx
        in      al, dx
        stosb
        mov     dx, 3CEh
        mov     al, 6
        out     dx, al
        inc     dx
        in      al, dx
        stosb
        ; pel mask
        mov     dx, 3C8h
        in      al, dx
        mov     dx, 3C6h
        in      al, dx
        stosb
        ; misc output (clock select bits 3:2)
        mov     dx, 3CCh
        in      al, dx
        stosb
        ; back to text
        mov     ax, 0003h
        int     10h
        ; ---- print
        mov     dx, m_mode
        call    print
        mov     ax, [mode]
        call    hex16
        mov     dx, m_r01
        call    print
        mov     ax, [r4f01]
        call    hex16
        mov     dx, m_r02
        call    print
        mov     ax, [r4f02]
        call    hex16
        call    crlf
        mov     dx, m_info
        call    print
        mov     ax, [info+16]
        call    hex16
        call    spc
        mov     ax, [info+18]
        call    hex16
        call    spc
        mov     ax, [info+20]
        call    hex16
        call    spc
        mov     al, [info+25]
        call    hex8
        call    spc
        mov     al, [info+29]
        call    hex8
        call    spc
        mov     al, [info+27]           ; memory model
        call    hex8
        call    crlf
        mov     dx, m_4f06
        call    print
        mov     ax, [r4f06]
        call    hex16
        call    spc
        mov     ax, [sl_bytes]
        call    hex16
        call    spc
        mov     ax, [sl_pix]
        call    hex16
        call    spc
        mov     ax, [sl_max]
        call    hex16
        call    spc
        mov     dx, m_4f07
        call    print
        mov     ax, [r4f07]
        call    hex16
        call    crlf
        mov     dx, m_crtc
        call    print
        mov     si, crtc
        mov     cx, 25
        call    hexrun
        mov     dx, m_crtc3
        call    print
        mov     cx, 8
        call    hexrun
        mov     dx, m_seq
        call    print
        mov     cx, 8
        call    hexrun
        mov     dx, m_atc
        call    print
        mov     cx, 3
        call    hexrun
        mov     dx, m_gr
        call    print
        mov     cx, 2
        call    hexrun
        mov     dx, m_mask
        call    print
        mov     cx, 1
        call    hexrun
        mov     dx, m_misc
        call    print
        mov     cx, 1
        call    hexrun
        mov     dx, m_3f
        call    print
        mov     al, [r3f]
        call    hex8
        call    crlf
        mov     ax, 4C00h
        int     21h

atc:    mov     dx, 3DAh
        in      al, dx
        mov     dx, 3C0h
        mov     al, cl
        or      al, 20h
        out     dx, al
        inc     dx
        in      al, dx
        stosb
        mov     dx, 3DAh
        in      al, dx
        mov     dx, 3C0h
        mov     al, 20h
        out     dx, al
        ret
hexrun: lodsb
        call    hex8
        call    spc
        loop    hexrun
        call    crlf
        ret
spc:    push    ax
        push    dx
        mov     dl, ' '
        mov     ah, 2
        int     21h
        pop     dx
        pop     ax
        ret
crlf:   push    dx
        mov     dx, m_crlf
        call    print
        pop     dx
        ret
print:  push    ax
        mov     ah, 9
        int     21h
        pop     ax
        ret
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

m_mode  db 'mode $'
m_r01   db ' 4F01=$'
m_r02   db ' 4F02=$'
m_info  db 'info: bpl x y bpp pages model = $'
m_4f06  db '4F06: ax bytes pix max = $'
m_4f07  db ' 4F07(y=YRes)=$'
m_crtc  db 'CRTC 00-18: $'
m_crtc3 db 'CRTC 30-37: $'
m_seq   db 'SEQ 00-07:  $'
m_atc   db 'ATC 10,13,16: $'
m_gr    db 'GR 05,06:   $'
m_mask  db 'PEL MASK:   $'
m_misc  db 'MISC 3CC:   $'
m_3f    db 'CRTC 3F:    $'
m_crlf  db 0Dh, 0Ah, '$'
mode    dw 0
r4f01   dw 0
r4f02   dw 0
r4f06   dw 0
r4f07   dw 0
r3f     db 0
sl_bytes dw 0
sl_pix  dw 0
sl_max  dw 0
crtc    times 64 db 0
info    times 256 db 0
