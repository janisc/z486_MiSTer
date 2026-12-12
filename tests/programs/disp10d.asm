; DISP10D.COM - set VBE mode 10Dh (320x200 15bpp), fill banks 0-1 red and banks 2-3 green
; through the 3CD bank register, hold ~6 s, then back to text and print CRTC 09h/13h/14h/17h.
; Rows 0-204 of the page live in banks 0-1; if the picture is line-doubled the whole screen
; is red, otherwise the lower part shows green (the memory beyond the page).
; nasm -f bin disp10d.asm -o DISP10D.COM
;
; Copyright (c) 2026, z486_MiSTer native VGA fork. BSD 2-Clause licence: see LICENSE.txt in this folder.
        org 100h
        cpu 386
start:
        mov     ax, 4F02h
        mov     bx, 010Dh
        int     10h
        mov     [r4f02], ax
        mov     ax, 0A000h
        mov     es, ax
        xor     bl, bl
.bank:  mov     dx, 3CDh
        mov     al, bl
        out     dx, al
        mov     ax, 7C00h               ; red 5:5:5
        cmp     bl, 2
        jb      .fill
        mov     ax, 03E0h               ; green 5:5:5
.fill:  xor     di, di
        mov     cx, 8000h
        rep     stosw
        inc     bl
        cmp     bl, 4
        jb      .bank
        push    ds
        pop     es
        ; hold ~4 s, then set CRTC 09h bit 7 (doublescan) keeping row max 1, hold ~4 s more
        mov     cx, 72
        call    hold
        mov     dx, 3D4h
        mov     al, 09h
        out     dx, al
        inc     dx
        mov     al, 0C1h
        out     dx, al
        mov     cx, 72
        call    hold
        ; CRTC 09/13/14/17
        mov     di, regs
        mov     cl, 09h
        call    rdcrtc
        mov     cl, 13h
        call    rdcrtc
        mov     cl, 14h
        call    rdcrtc
        mov     cl, 17h
        call    rdcrtc
        mov     ax, 0003h
        int     10h
        mov     dx, msg
        mov     ah, 9
        int     21h
        mov     ax, [r4f02]
        call    hex16
        mov     dx, msg2
        mov     ah, 9
        int     21h
        mov     si, regs
        mov     cx, 4
.pr:    lodsb
        call    hex8
        mov     dl, ' '
        mov     ah, 2
        int     21h
        loop    .pr
        mov     ax, 4C00h
        int     21h
hold:   mov     [hn], cx                ; int 1Ah clobbers cx
        mov     ah, 0
        int     1Ah
        mov     [t0], dx
.w:     mov     ah, 0
        int     1Ah
        sub     dx, [t0]
        cmp     dx, [hn]
        jb      .w
        ret
rdcrtc: mov     dx, 3D4h
        mov     al, cl
        out     dx, al
        inc     dx
        in      al, dx
        stosb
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
msg     db 'DISP10D: 4F02=$'
msg2    db '  CRTC 09 13 14 17 = $'
r4f02   dw 0
t0      dw 0
hn      dw 0
regs    times 8 db 0
