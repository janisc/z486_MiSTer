; GUSTEST.COM - Gravis UltraSound hardware check (z486 GUS proof of concept).
;   nasm -f bin -o GUSTEST.COM gustest.asm
; Card at 240h, IRQ 7, DMA 7 (ULTRASND=240,7,7,7,7). Prints:
;   RAM  : one byte poked at the start of each 256K bank and read back (A0 A1 A2 A3 = 1 MB)
;   DMA  : a 32-word upload over DMA channel 7, polled: terminal count seen in the GF1 status?
;          what the 8237 says (status, words left), then the bytes read back from the card
;   IRQ  : the same upload with IRQ 7 unmasked and a handler: how many interrupts arrived
; GUSTEST V runs the same with VBE mode 101h on screen (on z486 the SVGA line fetcher then shares the
; DDR3 port with the card's memory); redirect the output to a file, the screen is in graphics mode:
;   GUSTEST V > C:\GT.TXT
; The upload is 2048 words (4 KB).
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
WORDS   equ 2048

start:
        mov si, 81h
.sk:    lodsb
        cmp al, ' '
        je .sk
        and al, 0DFh
        mov [mode], al
        cmp al, 'V'
        jne .nov
        mov ax, 4F02h
        mov bx, 0101h
        int 10h
.nov:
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

        ; ---------------------------------------------------------------- RAM
        mov dx, m_ram
        call puts
        xor si, si
.wr:    mov ch, [banks+si]
        xor bp, bp
        mov cl, 0A0h
        add cx, si                      ; CL = A0h + bank index (SI < 4, no carry into CH)
        call g_poke
        inc si
        cmp si, 4
        jb .wr
        xor si, si
.rd:    mov ch, [banks+si]
        xor bp, bp
        call g_peek
        call hex8
        call space
        inc si
        cmp si, 4
        jb .rd
        call crlf

        ; ---------------------------------------------------------------- DMA, polled
        mov dx, m_dma
        call puts
        mov word [gus_reg42], 0100h     ; card address 02000h (word address 01000h)
        call dma_start
        call wait_tc                    ; AL = last value of 246h, CF = timeout
        mov [st246], al
        jc .to
        mov dx, m_tc
        jmp .pr
.to:    mov dx, m_timeout
.pr:    call puts
        call dma_report
        mov bl, 41h                     ; acknowledge the card's DMA interrupt
        call g_r8
        mov bl, 41h
        xor al, al
        call g_w8                       ; DMA off
        mov bp, 2000h
        call verify

        ; ---------------------------------------------------------------- DMA with IRQ 7
        mov dx, m_irq
        call puts
        mov ax, 350Fh
        int 21h
        mov [old_off], bx
        mov [old_seg], es
        mov ax, 250Fh
        mov dx, handler
        int 21h
        in al, 21h
        mov [old_mask], al
        and al, 7Fh
        out 21h, al

        mov word [gus_reg42], 0180h     ; card address 03000h
        call dma_start
        mov cx, 60h
.w1:    push cx
        xor cx, cx
.w2:    cmp byte [irq_count], 0
        jne .got
        loop .w2
        pop cx
        loop .w1
        jmp .done
.got:   pop cx
.done:  call delay
        mov al, [old_mask]
        out 21h, al
        push ds
        mov dx, [old_off]
        mov ax, [old_seg]
        mov ds, ax
        mov ax, 250Fh
        int 21h
        pop ds
        mov al, [irq_count]
        call hex8
        mov dx, m_irq2
        call puts
        mov dx, GSTAT
        in al, dx
        call hex8
        call crlf
        call dma_report
        mov bl, 41h
        call g_r8
        mov bl, 41h
        xor al, al
        call g_w8
        mov bp, 3000h
        call verify

        cmp byte [mode], 'V'
        jne .out
        mov ax, 0003h
        int 10h
.out:   mov ax, 4C00h
        int 21h

; ---------------------------------------------------------------- IRQ 7
handler:
        push ax
        push dx
        push ds
        push cs
        pop ds
        inc byte [irq_count]
        mov dx, GSTAT
        in al, dx
        mov dx, GREG
        mov al, 41h
        out dx, al
        mov dx, GHIGH
        in al, dx                       ; reading the DMA control register acknowledges
        mov al, 20h
        out 20h, al
        pop ds
        pop dx
        pop ax
        iret

; ---------------------------------------------------------------- DMA upload of buf over channel 7
dma_start:
        ; physical address of buf
        mov ax, ds
        mov dx, ax
        shr dx, 12
        shl ax, 4
        add ax, buf
        adc dx, 0                       ; DX:AX = physical address
        mov [page], dl
        test dl, 1                      ; a 16-bit channel's page is 128 KB: the buffer must not cross it
        jz .fits
        cmp ax, -2*WORDS
        jbe .fits
        mov dx, m_cross
        call puts
        mov ax, 4C01h
        int 21h
.fits:
        shr dx, 1
        rcr ax, 1                       ; AX = address bits 16..1 (word address)
        mov bx, ax

        mov al, 07h                     ; mask channel 7
        out 0D4h, al
        out 0D8h, al                    ; clear the byte pointer flip-flop
        mov al, 4Bh                     ; single, increment, memory to device, channel 7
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

        mov byte [irq_count], 0
        mov bl, 42h
        mov ax, [gus_reg42]
        call g_w16
        mov bl, 41h
        mov al, 25h                     ; enable, 16-bit channel, terminal count interrupt
        call g_w8
        ret

wait_tc:                                ; CF = 1 on timeout, AL = last status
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

dma_report:
        mov dx, m_r246
        call puts
        mov al, [st246]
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
        call hex8
        mov al, bl
        call hex8
        mov dx, m_addr
        call puts
        out 0D8h, al
        in al, 0CCh
        mov bl, al
        in al, 0CCh
        call hex8
        mov al, bl
        call hex8
        call crlf
        ret

verify:                                 ; BP = card address (low 16 bits, bank 0)
        mov dx, m_data
        call puts
        xor si, si
        xor di, di                      ; mismatches
.l:     push bp
        add bp, si
        xor ch, ch
        call g_peek
        pop bp
        cmp si, 12
        jae .nop
        push ax
        call hex8
        call space
        pop ax
.nop:   cmp al, [buf+si]
        je .same
        inc di
.same:  inc si
        cmp si, 2*WORDS
        jb .l
        mov dx, m_errs
        call puts
        mov ax, di
        push ax
        mov al, ah
        call hex8
        pop ax
        call hex8
        call crlf
        ret

; ---------------------------------------------------------------- GF1 registers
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
g_r8:                                   ; BL = register, AL = value read at 3x5
        mov dx, GREG
        mov al, bl
        out dx, al
        mov dx, GHIGH
        in al, dx
        ret
g_setaddr:                              ; CH = address bits 19..16, BP = bits 15..0
        mov bl, 43h
        mov ax, bp
        call g_w16
        mov bl, 44h
        mov al, ch
        call g_w8
        ret
g_poke:                                 ; CL = value
        call g_setaddr
        mov dx, GDRAM
        mov al, cl
        out dx, al
        ret
g_peek:                                 ; AL = value
        call g_setaddr
        mov dx, GDRAM
        in al, dx
        ret

; ---------------------------------------------------------------- console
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
space:  mov dl, ' '
        mov ah, 2
        int 21h
        ret
crlf:   mov dx, m_crlf
        jmp puts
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

m_banner db 'GUSTEST: card at 240h, IRQ 7, DMA 7', 13, 10, '$'
m_ram    db 'RAM  bank starts read back (A0 A1 A2 A3 = 1 MB): $'
m_dma    db 'DMA  polled: $'
m_tc     db 'terminal count seen', 13, 10, '$'
m_timeout db 'TIMEOUT, no terminal count', 13, 10, '$'
m_r246   db '     246h=$'
m_r8237  db '  8237 status=$'
m_left   db '  count=$'
m_addr   db '  address=$'
m_data   db '     card bytes: $'
m_errs   db ' mismatches=$'
m_irq    db 'IRQ  with handler on IRQ 7: interrupts=$'
m_irq2   db '  246h=$'
m_crlf   db 13, 10, '$'
m_cross  db 'the buffer crosses a DMA page here: load something resident first and run again', 13, 10, '$'
banks    db 00h, 04h, 08h, 0Ch
mode     db 0

gus_reg42 dw 0
old_off  dw 0
old_seg  dw 0
old_mask db 0
irq_count db 0
st246    db 0
page     db 0
        align 2
buf:
%assign i 0
%rep 2*WORDS
        db (i*7+3) & 0FFh
%assign i i+1
%endrep
