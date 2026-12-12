; DISP24.COM - VESA mode 112h (640x480x16M) test: gradient fill through the
; banked window (VBE 4F05), hold ~10 s, back to text, print the 4F02 result.
; Pixel = 3 bytes B,G,R: B = x*255/639, G = y*255/479, R = 128 (rows 0-7 pure red,
; column 0-7 pure green, for orientation).
; nasm -f bin disp24.asm -o DISP24.COM
;
; Copyright (c) 2026, z486_MiSTer native VGA fork. BSD 2-Clause licence: see LICENSE.txt in this folder.
        org 100h
        cpu 386
STRIDE  equ 1920
start:
        mov     ax, 4F02h
        mov     bx, 0112h
        int     10h
        mov     [r4f02], ax
        cmp     ax, 004Fh
        jne     .done
        mov     ax, 0A000h
        mov     es, ax
        mov     word [bank], 0FFFFh
        xor     ebp, ebp                ; y
.row:   xor     esi, esi                ; x
.px:    ; linear offset = y*STRIDE + x*3
        mov     eax, ebp
        imul    eax, STRIDE
        mov     ebx, esi
        lea     ebx, [ebx+ebx*2]
        add     eax, ebx
        mov     edx, eax
        shr     edx, 16                 ; bank
        cmp     dx, [bank]
        je      .samebank
        mov     [bank], dx
        push    eax
        mov     ax, 4F05h
        xor     bx, bx
        int     10h
        pop     eax
.samebank:
        mov     di, ax                  ; offset within bank (may wrap across bank at the end of a pixel:
                                        ; 65536 is divisible by... not by 3, so handle per byte)
        ; colour
        mov     ecx, esi
        imul    ecx, 255
        mov     ebx, 639
        push    edx
        xor     edx, edx
        mov     eax, ecx
        div     ebx
        mov     cl, al                  ; B
        mov     eax, ebp
        imul    eax, 255
        mov     ebx, 479
        xor     edx, edx
        div     ebx
        mov     ch, al                  ; G
        pop     edx
        mov     bl, 128                 ; R
        cmp     ebp, 8
        jae     .nored
        mov     cl, 0
        mov     ch, 0
        mov     bl, 255
.nored: cmp     esi, 8
        jae     .nogreen
        mov     cl, 0
        mov     ch, 255
        mov     bl, 0
.nogreen:
        ; write 3 bytes, each with its own bank check
        mov     al, cl
        call    putb
        mov     al, ch
        call    putb
        mov     al, bl
        call    putb
        inc     esi
        cmp     esi, 640
        jb      .px
        inc     ebp
        cmp     ebp, 480
        jb      .row
        ; hold ~10 s
        push    es
        xor     ax, ax
        mov     es, ax
        mov     eax, [es:046Ch]
        add     eax, 182
.hold:  cmp     eax, [es:046Ch]
        ja      .hold
        pop     es
.done:
        mov     ax, 0003h
        int     10h
        mov     dx, m_title
        mov     ah, 9
        int     21h
        mov     ax, [r4f02]
        call    put_hex16
        mov     dx, m_crlf
        mov     ah, 9
        int     21h
        mov     ax, 4C00h
        int     21h

; write byte al at es:di, advancing di; on wrap to 0 select the next bank
putb:
        stosb
        test    di, di
        jnz     .ok
        push    ax
        push    bx
        push    dx
        mov     dx, [bank]
        inc     dx
        mov     [bank], dx
        mov     ax, 4F05h
        xor     bx, bx
        int     10h
        pop     dx
        pop     bx
        pop     ax
.ok:    ret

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
bank    dw 0
m_title db 'DISP24 mode 112h 4F02 -> $'
m_crlf  db 0Dh, 0Ah, '$'
