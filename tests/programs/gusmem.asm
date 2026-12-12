; GUSMEM.COM - Gravis UltraSound memory through the DRAM port (3x7), in text mode, card otherwise idle.
;   nasm -f bin -o GUSMEM.COM gusmem.asm
; Fills 64 KB at card address 40000h with a pattern, then reads it back twice.
;   GUSMEM       fast fill: address register write and data write back to back, as a tight upload loop does
;   GUSMEM S     slow fill: a pause after every data write
;   GUSMEM V     fast fill, and the read-back sets the address twice before each read
; Prints the mismatches of each read pass, how many addresses were wrong in both passes (a byte that is
; wrong in both was stored wrong; one that is wrong once was read wrong), and the first eight
; (address, expected, read).
;
; Copyright (c) 2026, z486_MiSTer native VGA fork. BSD 2-Clause licence: see LICENSE.txt in this folder.
        bits 16
        cpu 386
        org 100h

BASE    equ 240h
GMIX    equ BASE
GREG    equ BASE+103h
GLOW    equ BASE+104h
GHIGH   equ BASE+105h
GDRAM   equ BASE+107h

start:
        cld
        mov si, 81h
.sk:    lodsb
        cmp al, ' '
        je .sk
        and al, 0DFh
        mov [mode], al
        mov dx, m_banner
        call puts
        mov dx, m_fast
        cmp byte [mode], 'S'
        jne .b
        mov dx, m_slow
.b:     call puts

        ; bitmap of the addresses that were wrong in pass 1 (8 KB after the program)
        mov di, bitmap
        mov cx, 4096
        xor ax, ax
        rep stosw

        ; GF1 reset and release
        mov bl, 4Ch
        xor al, al
        call g_w8
        call delay
        mov bl, 4Ch
        mov al, 1
        call g_w8
        call delay
        mov dx, GMIX
        mov al, 08h
        out dx, al

        ; ---------------------------------------------------------------- fill
        mov bl, 44h
        mov al, 4
        call g_w8
        xor bp, bp
.p:     mov bl, 43h
        mov ax, bp
        call g_w16
        mov ax, bp
        xor al, ah
        add al, 33h
        mov dx, GDRAM
        out dx, al
        cmp byte [mode], 'S'
        jne .np
        mov cx, 100
.ps:    loop .ps
.np:    inc bp
        jnz .p

        ; ---------------------------------------------------------------- read pass 1
        xor bp, bp
.r1:    call peek
        mov bx, bp
        xor bl, bh
        add bl, 33h
        cmp al, bl
        je .ok1
        inc word [bad1]
        mov si, bp                      ; remember the address in the bitmap
        mov cx, si
        shr si, 3
        and cl, 7
        mov ah, 1
        shl ah, cl
        or [bitmap+si], ah
        cmp word [bad1], 8              ; and the first eight in the list
        ja .ok1
        mov di, [lptr]
        mov [di], bp
        mov [di+2], bl
        mov [di+3], al
        add word [lptr], 4
.ok1:   inc bp
        jnz .r1

        ; ---------------------------------------------------------------- read pass 2
        xor bp, bp
.r2:    call peek
        mov bx, bp
        xor bl, bh
        add bl, 33h
        cmp al, bl
        je .ok2
        inc word [bad2]
        mov si, bp
        mov cx, si
        shr si, 3
        and cl, 7
        mov ah, 1
        shl ah, cl
        test [bitmap+si], ah
        jz .ok2
        inc word [both]
.ok2:   inc bp
        jnz .r2

        ; ---------------------------------------------------------------- report
        mov dx, m_p1
        call puts
        mov ax, [bad1]
        call hex16
        mov dx, m_p2
        call puts
        mov ax, [bad2]
        call hex16
        mov dx, m_both
        call puts
        mov ax, [both]
        call hex16
        call crlf
        mov si, list
.l:     cmp si, [lptr]
        jae .done
        mov dx, m_at
        call puts
        mov ax, [si]
        call hex16
        mov dx, m_exp
        call puts
        mov al, [si+2]
        call hex8
        mov dx, m_got
        call puts
        mov al, [si+3]
        call hex8
        call crlf
        add si, 4
        jmp .l
.done:  mov ax, 4C00h
        int 21h

peek:                                   ; BP = address (bank 4) -> AL
        mov bl, 43h
        mov ax, bp
        call g_w16
        cmp byte [mode], 'V'
        jne .one
        mov bl, 43h
        mov ax, bp
        call g_w16
.one:   mov dx, GDRAM
        in al, dx
        ret

g_w8:                                   ; BL = register, AL = value
        push ax
        mov dx, GREG
        mov al, bl
        out dx, al
        pop ax
        mov dx, GHIGH
        out dx, al
        ret
g_w16:                                  ; BL = register, AX = value
        push ax
        mov dx, GREG
        mov al, bl
        out dx, al
        pop ax
        mov dx, GLOW
        out dx, ax
        ret
delay:  push cx
        mov cx, 8
.a:     push cx
        xor cx, cx
.b:     loop .b
        pop cx
        loop .a
        pop cx
        ret
puts:   mov ah, 9
        int 21h
        ret
crlf:   mov dx, m_crlf
        jmp puts
hex16:  push ax
        mov al, ah
        call hex8
        pop ax
hex8:   push ax
        shr al, 4
        call .n
        pop ax
        and al, 0Fh
.n:     add al, '0'
        cmp al, '9'
        jbe .p
        add al, 7
.p:     mov dl, al
        mov ah, 2
        int 21h
        ret

m_banner db 'GUSMEM: 64K at card address 40000h through the DRAM port, $'
m_fast   db 'fast fill', 13, 10, '$'
m_slow   db 'slow fill', 13, 10, '$'
m_p1     db 'mismatches in read pass 1: $'
m_p2     db '  pass 2: $'
m_both   db '  in both: $'
m_at     db '  address 4$'
m_exp    db ' expected $'
m_got    db ' read $'
m_crlf   db 13, 10, '$'
mode     db 0
        align 2
bad1     dw 0
bad2     dw 0
both     dw 0
lptr     dw list
list     times 32 db 0
        align 2
bitmap:
