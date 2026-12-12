; DACCMD.COM - for a list of VESA modes: set the mode (4F02), read port 3C6h
; (on the current core the BIOS's HiColor DAC command write lands there), and
; also read the 5th 3C6h access after four reads (hidden register, if any).
; Prints mode, 4F02 result, 3C6 value, hidden value, after returning to text mode.
;
; Copyright (c) 2026, z486_MiSTer native VGA fork. BSD 2-Clause licence: see LICENSE.txt in this folder.
        org 100h
        cpu 386
start:
        mov     si, modes
        mov     di, results
.next:  lodsw
        test    ax, ax
        jz      .done
        mov     bx, ax
        mov     ax, 4F02h
        int     10h
        stosw                           ; 4F02 result
        mov     dx, 3C8h
        in      al, dx                  ; reset any counter
        mov     dx, 3C6h
        in      al, dx
        stosb                           ; plain 3C6 read
        mov     dx, 3C8h
        in      al, dx
        mov     dx, 3C6h
        in      al, dx
        in      al, dx
        in      al, dx
        in      al, dx
        in      al, dx                  ; 5th access
        stosb
        jmp     .next
.done:
        mov     ax, 0003h
        int     10h
        mov     si, modes
        mov     bx, results
.pr:    lodsw
        test    ax, ax
        jz      .end
        push    ax
        mov     dx, m_mode
        call    print
        pop     ax
        call    hex16
        mov     dx, m_res
        call    print
        mov     ax, [bx]
        call    hex16
        mov     dx, m_3c6
        call    print
        mov     al, [bx+2]
        call    hex8
        mov     dx, m_hid
        call    print
        mov     al, [bx+3]
        call    hex8
        mov     dx, m_crlf
        call    print
        add     bx, 4
        jmp     .pr
.end:   mov     ax, 4C00h
        int     21h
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
modes   dw 0101h, 0103h, 0105h, 0110h, 0111h, 0112h, 0113h, 0114h, 0115h, 0116h, 0117h, 0118h, 0
m_mode  db 'mode $'
m_res   db ': 4F02=$'
m_3c6   db ' 3C6=$'
m_hid   db ' hidden=$'
m_crlf  db 0Dh, 0Ah, '$'
results times 64 db 0
