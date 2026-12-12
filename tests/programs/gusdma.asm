; GUSDMA.COM - Gravis UltraSound DMA read-back test (GUS DRAM -> host over DMA channel 7).
;   nasm -f bin -o GUSDMA.COM gusdma.asm
; Card at 240h, IRQ 7, DMA 7 (ULTRASND=240,7,7,7,7), text mode, card otherwise idle.
; Fills 4 KB at card address 40000h through the DRAM port (3x7) with a pattern, then reads the
; same 4 KB back into host memory with a GUS-to-PC DMA transfer (GF1 register 41h bit 1 set,
; the 8237 in write-to-memory mode), waits for the terminal count, and compares. Prints the
; GF1 status at the end, what the 8237 says (status, words left), the mismatch count and the
; first eight (offset, expected, read). Made for ao486's "DMA_read fix" (xolod79, PR #237):
; before it the read strobe could fire more than once per slot, which shows here as a
; shifted or duplicated buffer; after it zero mismatches.
; GUSDMA R repeats the DMA read four times and reports each (a second pass with the card warm).
;
; Copyright (c) 2026, z486_MiSTer native VGA fork. BSD 2-Clause licence: see LICENSE.txt in this folder.
        bits 16
        cpu 386
        org 100h

BASE    equ 240h
GMIX    equ BASE
GSTAT   equ BASE+6
GREG    equ BASE+103h
GLOW    equ BASE+104h
GHIGH   equ BASE+105h
GDRAM   equ BASE+107h
WORDS   equ 2048                        ; 4 KB
GUSADR  equ 40000h                      ; card address of the test block (bank 4)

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

        ; GF1 reset and release, IRQ/DMA latches enabled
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

        ; ---------------------------------------------------------------- fill through the DRAM port
        mov dx, m_fill
        call puts
        mov bl, 44h                     ; DRAM I/O address, upper bits: bank 4
        mov al, 4
        call g_w8
        xor bp, bp                      ; BP = offset 0..4095 within the block
.fill:  mov bl, 43h
        mov ax, bp
        call g_w16
        mov ax, bp
        call pattern                    ; AL = pattern byte for offset BP
        mov dx, GDRAM
        out dx, al
        inc bp
        cmp bp, 2*WORDS
        jb .fill
        mov dx, m_ok
        call puts

        ; ---------------------------------------------------------------- DMA read, 1 or 4 passes
        mov byte [pass], 1
        mov cl, 1
        cmp byte [mode], 'R'
        jne .np
        mov cl, 4
.np:    mov [passes], cl
.pass:  mov dx, m_pass
        call puts
        mov al, [pass]
        add al, '0'
        call putc
        mov dx, m_colon
        call puts
        ; clear the buffer
        mov di, buf
        mov cx, WORDS
        mov ax, 0EEEEh
        rep stosw
        call dma_read
        call wait_tc
        mov [tc_ok], al                 ; last GF1 status
        pushf
        mov bl, 41h                     ; DMA off; reading 41h acknowledges the TC interrupt
        xor al, al
        call g_w8
        mov bl, 41h
        call g_r8
        popf
        jnc .tcok
        mov dx, m_notc
        call puts
.tcok:  call report_8237
        call compare
        inc byte [pass]
        mov al, [pass]
        cmp al, [passes]
        jbe .pass

        mov ax, 4C00h
        int 21h

; ---------------------------------------------------------------- the pattern: offset -> byte
pattern:                                ; AX = offset -> AL = (offset * 7 + 3) ^ (offset >> 8)
        push bx
        mov bx, ax
        imul ax, ax, 7
        add ax, 3
        xor al, bh
        pop bx
        ret

; ---------------------------------------------------------------- DMA read of WORDS words into buf (channel 7)
dma_read:
        mov ax, ds
        mov dx, ax
        shr dx, 12
        shl ax, 4
        add ax, buf
        adc dx, 0                       ; DX:AX = physical address of buf
        mov [page], dl
        test dl, 1                      ; a 16-bit channel's page is 128 KB: the buffer must not cross it
        jz .fits
        cmp ax, -2*WORDS
        jbe .fits
        mov dx, m_cross
        call puts
        mov ax, 4C01h
        int 21h
.fits:  shr dx, 1
        rcr ax, 1                       ; AX = address bits 16..1 (word address)
        mov bx, ax

        mov al, 07h                     ; mask channel 7
        out 0D4h, al
        out 0D8h, al                    ; clear the byte pointer flip-flop
        mov al, 47h                     ; single, increment, device to memory (write), channel 7
        out 0D6h, al
        mov al, bl
        out 0CCh, al
        mov al, bh
        out 0CCh, al
        mov al, (WORDS-1) & 0FFh
        out 0CEh, al
        mov al, (WORDS-1) >> 8
        out 0CEh, al
        mov al, [page]
        out 8Ah, al
        mov al, 03h                     ; unmask channel 7
        out 0D4h, al

        mov bl, 42h                     ; GF1 DMA address: card address >> 4
        mov ax, GUSADR >> 4
        call g_w16
        mov bl, 41h
        mov al, 27h                     ; enable, GUS to PC, 16-bit channel, terminal count interrupt
        call g_w8
        ret

wait_tc:                                ; CF = 1 on timeout, AL = last GF1 status
        mov cx, 60h
.o:     push cx
        xor cx, cx
.i:     mov dx, GSTAT
        in al, dx
        test al, 80h
        jnz .ok
        loop .i
        pop cx
        loop .o
        stc
        ret
.ok:    pop cx
        clc
        ret

report_8237:
        mov dx, m_r246
        call puts
        mov al, [tc_ok]
        call hex8
        mov dx, m_r8237
        call puts
        in al, 0D0h
        call hex8
        mov dx, m_left
        call puts
        out 0D8h, al
        in al, 0CEh
        mov bl, al
        in al, 0CEh
        mov ah, al
        mov al, bl
        call hex16
        call crlf
        ret

; ---------------------------------------------------------------- compare buf with the pattern
compare:
        xor bp, bp                      ; offset
        xor si, si                      ; mismatches
        xor di, di                      ; printed
.c:     mov ax, bp
        call pattern
        mov ah, al
        mov al, [buf+bp]
        cmp al, ah
        je .n
        inc si
        cmp di, 8
        jae .n
        inc di
        push ax                         ; AH = expected, AL = read (puts clobbers AX)
        mov dx, m_at
        call puts
        mov ax, bp
        call hex16
        mov dx, m_exp
        call puts
        pop ax
        push ax
        mov al, ah
        call hex8
        mov dx, m_got
        call puts
        pop ax
        call hex8
        call crlf
.n:     inc bp
        cmp bp, 2*WORDS
        jb .c
        mov dx, m_mism
        call puts
        mov ax, si
        call dec16
        mov dx, m_of
        call puts
        mov ax, 2*WORDS
        call dec16
        call crlf
        ret

; ---------------------------------------------------------------- GF1 register access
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
g_r8:                                   ; BL = register -> AL (read at 3x5)
        mov dx, GREG
        mov al, bl
        or al, 80h
        out dx, al
        mov dx, GHIGH
        in al, dx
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

; ---------------------------------------------------------------- output
puts:   mov ah, 9
        int 21h
        ret
putc:   mov dl, al
        mov ah, 2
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
        jbe putc
        add al, 7
        jmp putc
dec16:                                  ; AX decimal
        push bx
        push cx
        push dx
        mov bx, 10
        xor cx, cx
.d:     xor dx, dx
        div bx
        push dx
        inc cx
        test ax, ax
        jnz .d
.p:     pop ax
        add al, '0'
        call putc
        loop .p
        pop dx
        pop cx
        pop bx
        ret

mode    db 0
pass    db 1
passes  db 1
page    db 0
tc_ok   db 0
m_banner db 'GUSDMA: card at 240h, DMA 7, 4 KB at card address 40000h', 13, 10, '$'
m_fill   db 'fill through the DRAM port: $'
m_ok     db 'done', 13, 10, '$'
m_pass   db 'DMA read pass $'
m_colon  db ': $'
m_notc   db 'no terminal count in the GF1 status (timeout) $'
m_r246   db 'GF1 status $'
m_r8237  db ', 8237 status $'
m_left   db ', words left $'
m_at     db '  at $'
m_exp    db ' expected $'
m_got    db ' read $'
m_mism   db 'mismatches: $'
m_of     db ' of $'
m_cross  db 'the buffer crosses a DMA page here: load something resident first and run again', 13, 10, '$'
m_crlf   db 13, 10, '$'

        align 16
buf:    times 2*WORDS db 0
