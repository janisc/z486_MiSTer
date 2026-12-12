; LINES4.COM - four thin vertical lines at each side edge of the picture, in three screens.
;   nasm -f bin -o LINES4.COM lines4.asm
;
; For checking that a display or a scaler shows the whole width of the picture. Each screen has four white
; vertical lines at the left edge and four at the right; a key goes on to the next screen, the last key back
; to DOS.
;   1  80-column text (720x400): lines one dot wide, in dots 0, 2, 4, 6 and 712, 714, 716, 718
;                                (two home-made characters; dot 719 stays dark in text mode)
;   2  320x200, 256 colours:     lines one pixel wide, in pixels 0, 2, 4, 6 and 313, 315, 317, 319
;   3  640x480, 16 colours:      lines one dot wide, in dots 0, 2, 4, 6 and 633, 635, 637, 639
; A line missing at the left means that side is cut; a dark strip outside the lines at the right is a gap.
; 8086 code, any VGA.
;
; Copyright (c) 2026, z486_MiSTer native VGA fork. BSD 2-Clause licence: see LICENSE.txt in this folder.
        bits 16
        cpu 8086
        org 100h

start:  cld
        ; ---- 1: text. Character C0h becomes dots 0,2,4,6 of its cell, character 80h dots 1,3,5,7.
        mov ax, 0003h
        int 10h
        push ds
        pop es
        mov ax, 1100h                   ; load a character pattern, 16 lines
        mov bx, 1000h
        mov cx, 1
        mov dx, 00C0h
        mov bp, glyph_l
        int 10h
        mov ax, 1100h
        mov bx, 1000h
        mov cx, 1
        mov dx, 0080h
        mov bp, glyph_r
        int 10h
        mov ax, 0B800h
        mov es, ax
        xor di, di
        mov cx, 25
.trow:  mov word [es:di], 0FC0h
        mov word [es:di + 158], 0F80h
        add di, 160
        loop .trow
        mov dx, 0C0Ah
        mov si, msg1
        call caption
        call key

        ; ---- 2: 320x200
        mov ax, 0013h
        int 10h
        mov ax, 0A000h
        mov es, ax
        xor di, di
        mov cx, 200
.grow:  mov al, 0Fh
        mov [es:di], al
        mov [es:di + 2], al
        mov [es:di + 4], al
        mov [es:di + 6], al
        mov [es:di + 313], al
        mov [es:di + 315], al
        mov [es:di + 317], al
        mov [es:di + 319], al
        add di, 320
        loop .grow
        mov dx, 0C04h
        mov si, msg2
        call caption
        call key

        ; ---- 3: 640x480, 80 bytes a line, all planes written at once
        mov ax, 0012h
        int 10h
        mov ax, 0A000h
        mov es, ax
        xor di, di
        mov cx, 480
.prow:  mov byte [es:di], 0AAh
        mov byte [es:di + 79], 55h
        add di, 80
        loop .prow
        mov dx, 0E0Ah
        mov si, msg3
        call caption
        call key

        mov ax, 0003h
        int 10h
        mov ax, 4C00h
        int 21h

key:    xor ah, ah
        int 16h
        ret

; the text at DS:SI (ends with 0) at row DH, column DL, in white
caption:
        mov ah, 2
        xor bh, bh
        int 10h
.c:     lodsb
        or al, al
        jz .e
        mov ah, 0Eh
        mov bx, 000Fh
        int 10h
        jmp .c
.e:     ret

glyph_l: times 16 db 0AAh
glyph_r: times 16 db 055h
msg1:   db '1 of 3  text 720x400: four thin lines at each side?  Any key', 0
msg2:   db '2 of 3  320x200: four lines each', 0
msg3:   db '3 of 3  640x480: four thin lines at each side?  Any key', 0
