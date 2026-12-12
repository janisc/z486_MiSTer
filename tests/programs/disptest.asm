; DISPTEST.COM - visible check of the 640x480x256 path.
;   1. set VBE mode 101h, count non-zero bytes in banks 0-4 (was VRAM cleared?)
;   2. fill banks 0-4 with vertical colour bars (pixel = x/8 + 16*bank) via OUT 3CD
;   3. load a palette ramp through 3C8/3C9 (index i -> r=i, g=255-i, b=i/2), waiting
;      for a vertical retrace edge on 3DA first (like a game would)
;   4. hold the picture for ~5 s, then back to text mode and print the counts
; nasm -f bin disptest.asm -o DISPTEST.COM
;
; Copyright (c) 2026, z486_MiSTer native VGA fork. BSD 2-Clause licence: see LICENSE.txt in this folder.

        org 100h
        cpu 386

start:
        mov     ax, 4F02h
        mov     bx, 0101h
        int     10h
        mov     [r4f02], ax

        ; ---- 2. fill: rows of 640 bytes, pixel = (x>>3) + bank*16
        mov     ax, 0A000h
        mov     es, ax
        xor     bl, bl                  ; bank
        xor     al, al
        mov     dx, 3CDh
        out     dx, al
        xor     di, di                  ; offset within bank
        mov     ebp, 0                  ; linear byte counter (0..307199)
.fill:
        ; x = linear mod 640  -> we keep a column counter in cx
        xor     cx, cx
.px:    mov     ax, cx
        shr     ax, 3
        mov     ah, bl
        shl     ah, 4
        add     al, ah
        mov     [es:di], al
        inc     di
        jnz     .nowrap
        inc     bl                      ; next bank
        mov     al, bl
        shl     al, 4
        or      al, bl
        mov     dx, 3CDh
        out     dx, al
.nowrap:
        inc     cx
        cmp     cx, 640
        jb      .px
        inc     ebp
        cmp     ebp, 480
        jb      .fill

        ; ---- 3. palette ramp after a retrace edge
        mov     dx, 3DAh
.w1:    in      al, dx
        test    al, 8
        jnz     .w1
.w2:    in      al, dx
        test    al, 8
        jz      .w2
        mov     dx, 3C8h
        xor     al, al
        out     dx, al
        inc     dx
        xor     cx, cx
.pal:   mov     al, cl
        shr     al, 2                   ; r = i/4 (6-bit)
        out     dx, al
        mov     al, 63
        sub     al, cl
        shr     al, 2
        and     al, 3Fh
        mov     ah, cl
        shr     ah, 2
        mov     al, 63
        sub     al, ah                  ; g = 63 - i/4
        out     dx, al
        mov     al, cl
        shr     al, 3                   ; b = i/8
        out     dx, al
        inc     cx
        cmp     cx, 256
        jb      .pal

        ; ---- 4. hold ~5 s
        push    es
        xor     ax, ax
        mov     es, ax
        mov     eax, [es:046Ch]
        add     eax, 145
.hold:  cmp     eax, [es:046Ch]
        ja      .hold
        pop     es

        ; ---- 1. count non-zero bytes per bank
        mov     ax, 0A000h
        mov     es, ax
        xor     bl, bl
.cb:    mov     al, bl
        shl     al, 4
        or      al, bl
        mov     dx, 3CDh
        out     dx, al
        xor     di, di
        xor     ecx, ecx
.cnt:   cmp     byte [es:di], 0
        je      .z
        inc     ecx
.z:     inc     di
        jnz     .cnt
        movzx   si, bl
        shl     si, 2
        mov     [nz+si], ecx
        inc     bl
        cmp     bl, 5
        jb      .cb


        mov     ax, 0003h
        int     10h
        mov     dx, m_title
        call    print
        mov     ax, [r4f02]
        call    put_hex16
        mov     dx, m_nz
        call    print
        xor     si, si
.pn:    mov     eax, [nz+si]
        call    put_dec
        mov     dx, m_sp
        call    print
        add     si, 4
        cmp     si, 20
        jb      .pn
        mov     dx, m_crlf
        call    print
        mov     ax, 4C00h
        int     21h

print:  push    ax
        mov     ah, 9
        int     21h
        pop     ax
        ret
put_dec:
        push    ebx
        push    ecx
        push    edx
        mov     ebx, 10
        xor     cx, cx
.d:     xor     edx, edx
        div     ebx
        push    dx
        inc     cx
        test    eax, eax
        jnz     .d
.p:     pop     dx
        add     dl, '0'
        mov     ah, 2
        int     21h
        loop    .p
        pop     edx
        pop     ecx
        pop     ebx
        ret
put_hex16:
        push    ax
        mov     al, ah
        call    put_hex8
        pop     ax
put_hex8:
        push    ax
        shr     al, 4
        call    put_nib
        pop     ax
put_nib:
        push    dx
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

r4f02   dw 0
nz      times 5 dd 0
m_title db 'DISPTEST 4F02 101h -> $'
m_nz    db '  non-zero bytes after fill, banks 0-4: $'
m_sp    db ' $'
m_crlf  db 0Dh, 0Ah, '$'
