; STATTEST.COM - count VGA input status 1 (3DAh) transitions per second in
; text mode 03h, mode 13h and VBE mode 101h.  For each mode it prints:
;   VR = rising edges of bit 3 (vertical retrace)  -> expect ~60-70
;   DE = rising edges of bit 0 (display disabled)   -> expect thousands (per scan line)
;   RD = number of 3DA reads made in the second
; Also shows the fraction of samples with bit 3 set (percent) so a stuck bit is obvious.
;
; nasm -f bin stattest.asm -o STATTEST.COM
;
; Copyright (c) 2026, z486_MiSTer native VGA fork. BSD 2-Clause licence: see LICENSE.txt in this folder.

        org 100h
        cpu 386

start:
        mov     si, 81h
.sk:    lodsb
        cmp     al, ' '
        je      .sk
        dec     si
        cmp     al, 0Dh
        je      .noarg
        call    parse_hex
        mov     [vmode], bx
.noarg:
        ; ---- text mode
        mov     ax, 0003h
        int     10h
        call    measure
        ; store results
        mov     [res+0], eax
        mov     [res+4], ebx
        mov     [res+8], ecx
        mov     [res+12], edx
        call    store_extra_0

        ; ---- mode 13h
        mov     ax, 0013h
        int     10h
        call    measure
        mov     [res+32], eax
        mov     [res+36], ebx
        mov     [res+40], ecx
        mov     [res+44], edx
        call    store_extra_1

        ; ---- VBE 101h
        mov     ax, 4F02h
        mov     bx, [vmode]
        int     10h
        mov     [r4f02], ax
        call    measure
        mov     [res+64], eax
        mov     [res+68], ebx
        mov     [res+72], ecx
        mov     [res+76], edx
        call    store_extra_2

        mov     ax, 0003h
        int     10h

        mov     dx, m_title
        call    print
        mov     ax, [r4f02]
        call    put_hex16
        mov     dx, m_crlf
        call    print

        mov     si, res
        mov     dx, m_m03
        call    print_row
        mov     dx, m_m13
        call    print_row
        mov     dx, m_m101
        call    print_row

        mov     ax, 4C00h
        int     21h

store_extra_0:
        push    eax
        mov     eax, [runmax]
        mov     [res+16], eax
        mov     eax, [gapmin]
        mov     [res+20], eax
        pop     eax
        ret
store_extra_1:
        push    eax
        mov     eax, [runmax]
        mov     [res+48], eax
        mov     eax, [gapmin]
        mov     [res+52], eax
        pop     eax
        ret
store_extra_2:
        push    eax
        mov     eax, [runmax]
        mov     [res+80], eax
        mov     eax, [gapmin]
        mov     [res+84], eax
        pop     eax
        ret

; measure for 18 BIOS ticks (~1 s): eax = VR edges, ebx = DE edges, ecx = reads, edx = samples with bit3 set
measure:
        push    es
        xor     ax, ax
        mov     es, ax
        mov     eax, [es:046Ch]
.sync:  cmp     eax, [es:046Ch]         ; wait for a tick edge
        je      .sync
        mov     edi, [es:046Ch]
        add     edi, 18
        mov     dword [vredges], 0
        mov     dword [deedges], 0
        xor     ecx, ecx                ; reads
        xor     edx, edx                ; bit3 set samples
        mov     byte [prev], 0
        mov     dword [run], 0
        mov     dword [runmax], 0
        mov     dword [gap], 0
        mov     dword [gapmin], 0FFFFFFFFh
.loop:
        push    dx
        mov     dx, 3DAh
        in      al, dx
        pop     dx
        mov     [cur], al
        inc     ecx
        test    al, 8
        jz      .clr
        inc     edx
        inc     dword [run]
        mov     eax, [run]
        cmp     eax, [runmax]
        jbe     .no3
        mov     [runmax], eax
        jmp     .no3
.clr:   cmp     dword [run], 0
        je      .gapinc
        mov     dword [run], 0          ; run just ended: start counting the gap
        mov     dword [gap], 0
        jmp     .no3
.gapinc:
        inc     dword [gap]
.no3:
        ; rising edges = bits set now and clear in the previous read (counters live in memory:
        ; an earlier version used AH as scratch while EAX held the edge count, which doubled it)
        mov     al, [prev]
        not     al
        and     al, [cur]
        test    al, 8
        jz      .nv
        inc     dword [vredges]
        mov     eax, [gap]
        cmp     eax, [gapmin]
        jae     .nv
        test    eax, eax
        jz      .nv
        mov     [gapmin], eax
.nv:    test    al, 1
        jz      .nd
        inc     dword [deedges]
.nd:    mov     al, [cur]
        mov     [prev], al
        mov     eax, [es:046Ch]
        cmp     eax, edi
        jb      .loop
        mov     eax, [vredges]
        mov     ebx, [deedges]
        pop     es
        ret

print_row:                              ; dx = label, si -> 16 bytes of results
        call    print
        mov     dx, m_vr
        call    print
        mov     eax, [si]
        call    put_dec
        mov     dx, m_de
        call    print
        mov     eax, [si+4]
        call    put_dec
        mov     dx, m_rd
        call    print
        mov     eax, [si+8]
        call    put_dec
        mov     dx, m_b3
        call    print
        mov     eax, [si+12]
        call    put_dec
        mov     dx, m_run
        call    print
        mov     eax, [si+16]
        call    put_dec
        mov     dx, m_gap
        call    print
        mov     eax, [si+20]
        call    put_dec
        mov     dx, m_crlf
        call    print
        add     si, 32
        ret

print:  push    ax
        mov     ah, 9
        int     21h
        pop     ax
        ret

put_dec:                                ; eax unsigned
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

parse_hex:                              ; si -> text, returns bx
        xor     bx, bx
.l:     lodsb
        cmp     al, '0'
        jb      .e
        cmp     al, '9'
        jbe     .d
        or      al, 20h
        cmp     al, 'a'
        jb      .e
        cmp     al, 'f'
        ja      .e
        sub     al, 'a'-10
        jmp     .s
.d:     sub     al, '0'
.s:     shl     bx, 4
        or      bl, al
        jmp     .l
.e:     dec     si
        ret

prev    db 0
vmode   dw 0101h
r4f02   dw 0
r_vr    dw 0
res     times 96 db 0
cur     db 0
vredges dd 0
deedges dd 0
run     dd 0
runmax  dd 0
gap     dd 0
gapmin  dd 0
m_title db 'STATTEST 3DA status counters per ~1s (18 ticks), 4F02 101h -> $'
m_crlf  db 0Dh, 0Ah, '$'
m_m03   db 'mode 03h : $'
m_m13   db 'mode 13h : $'
m_m101  db 'VBE mode : $'
m_vr    db 'VR edges $'
m_de    db '  DE edges $'
m_rd    db '  reads $'
m_b3    db '  set $'
m_run   db '  maxrun $'
m_gap   db '  mingap $'
