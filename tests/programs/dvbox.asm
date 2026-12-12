; DVBOX.COM [mode] - fill the whole picture of a standard video mode with white and wait for a key.
;   nasm -f bin -o DVBOX.COM dvbox.asm
;
; For measuring where the picture sits in a video stream: a solid white rectangle exactly as wide and as high
; as the mode's picture, on black. The mode is a BIOS mode number in hex; without one it is 3 (80x25 text).
;   DVBOX        80x25 text, 720x400
;   DVBOX 1      40x25 text
;   DVBOX 13     320x200, 256 colours
;   DVBOX 12     640x480, 16 colours (also D, E, 10)
;   DVBOX 6      CGA 640x200 (also 4, 5)
;   DVBOX 103    a VESA mode (any number above FF): 800x600 in 256 colours; 112 = 640x480 in 24 bits, 105 = 1024x768
; Any key returns to text mode 3. 8086 code.
;
; Copyright (c) 2026, z486_MiSTer native VGA fork. BSD 2-Clause licence: see LICENSE.txt in this folder.
        bits 16
        cpu 8086
        org 100h

start:  cld
        mov si, 81h
        xor bx, bx
.next:  lodsb
        cmp al, 0Dh
        je .done
        cmp al, ' '
        je .next
        or al, 20h
        cmp al, '0'
        jb .done
        cmp al, '9'
        jbe .dig
        cmp al, 'a'
        jb .done
        cmp al, 'f'
        ja .done
        sub al, 'a' - 10
        jmp .add
.dig:   sub al, '0'
.add:   mov cl, 4
        shl bx, cl
        or bl, al
        mov byte [given], 1
        jmp .next
.done:  cmp byte [given], 0
        jne .set
        mov bl, 3
.set:   or bh, bh
        jnz vbe
        mov [mode], bl
        xor ah, ah
        mov al, bl
        int 10h
        mov al, [mode]
        cmp al, 3
        jbe .text
        cmp al, 7
        je .mono
        cmp al, 6
        jbe .cga
        cmp al, 13h
        je .m13
        mov ax, 0A000h                  ; planar modes: all planes are enabled after the mode set
        mov es, ax
        xor di, di
        mov ax, 0FFFFh
        mov cx, 8000h
        rep stosw
        jmp .wait
.mono:  mov ax, 0B000h
        jmp .tfill
.text:  mov ax, 0B800h
.tfill: mov es, ax                      ; full blocks, bright white on black; in the 9-dot modes the ninth
        xor di, di                      ; column repeats the eighth for this character
        mov ax, 0FDBh
        mov cx, 2000
        rep stosw
        mov ah, 1                       ; cursor off
        mov cx, 2000h
        int 10h
        jmp .wait
.cga:   mov ax, 0B800h
        mov es, ax
        xor di, di
        mov ax, 0FFFFh
        mov cx, 2000h
        rep stosw
        jmp .wait
.m13:   mov ax, 0A000h
        mov es, ax
        xor di, di
        mov ax, 0F0Fh
        mov cx, 32000
        rep stosw
.wait:
wait_key:
        xor ah, ah
        int 16h
leave:  mov ax, 0003h
        int 10h
        mov ax, 4C00h
        int 21h

; ---- a VESA mode: every byte of the picture's memory white, bank by bank through window A
vbe:    mov [vmode], bx
        mov ax, 4F01h                   ; mode information: line length, lines, bits per pixel, window
        mov cx, bx
        mov di, modeinfo
        int 10h
        cmp ax, 004Fh
        jne leave
        mov ax, 4F02h
        mov bx, [vmode]
        int 10h
        cmp ax, 004Fh
        jne leave
        mov al, 0FFh                    ; white in the 15, 16, 24 and 32 bit modes
        cmp byte [modeinfo + 19h], 8
        jne .v1
        mov al, 0Fh                     ; palette entry 15 in a 256-colour mode
.v1:    mov ah, al
        mov [fillw], ax
        mov ax, [modeinfo + 10h]        ; bytes per line x lines, rounded up to whole 64 KB banks
        mul word [modeinfo + 14h]
        add ax, 0FFFFh
        adc dx, 0
        mov [banks], dx
        mov ax, 64
        xor dx, dx
        mov cx, [modeinfo + 4]          ; window granularity in KB
        jcxz .g
        div cx
        mov [per64k], ax
.g:     xor si, si
.bank:  mov ax, si
        mul word [per64k]
        mov dx, ax
        mov ax, 4F05h
        xor bx, bx
        int 10h
        mov es, [modeinfo + 8]
        xor di, di
        mov ax, [fillw]
        mov cx, 8000h
        cld
        rep stosw
        push ds
        pop es
        inc si
        cmp si, [banks]
        jb .bank
        jmp wait_key

given:  db 0
mode:   db 3
vmode:  dw 0
fillw:  dw 0
banks:  dw 0
per64k: dw 1
modeinfo: times 256 db 0
