; LINES4.IMG - LINES4 as a bootable floppy: the whole test is the boot sector, no DOS needed.
;   nasm -f bin -o lines4boot.bin lines4boot.asm      (512 bytes; pad with zeros to 1474560 for a 1.44 MB image)
;
; Mount the image as Floppy A:, boot from the floppy (OSD, Hardware, "Boot 1st" = Floppy/Hard Disk or Floppy)
; and reset. Three screens, a key goes on:
;   1  80-column text (720x400): four one-dot lines at each side, dots 0, 2, 4, 6 and 712, 714, 716, 718
;   2  320x200:                  four one-pixel lines at each side, pixels 0, 2, 4, 6 and 313, 315, 317, 319
;   3  640x480:                  four one-dot lines at each side, dots 0, 2, 4, 6 and 633, 635, 637, 639
; After the third key it says so and stops; eject the image and reset.
;
; Copyright (c) 2026, z486_MiSTer native VGA fork. BSD 2-Clause licence: see LICENSE.txt in this folder.
        bits 16
        cpu 8086
        org 7C00h

start:  cli
        xor ax, ax
        mov ds, ax
        mov ss, ax
        mov sp, 7C00h
        sti
        cld

        ; ---- 1: text. Character C0h becomes dots 0,2,4,6 of its cell, character 80h dots 1,3,5,7.
        mov ax, 0003h
        int 10h
        push ds
        pop es
        mov dx, 00C0h
        mov bp, glyph_l
        call font
        mov dx, 0080h
        mov bp, glyph_r
        call font
        mov ax, 0B800h
        mov es, ax
        xor di, di
        mov cx, 25
.trow:  mov word [es:di], 0FC0h
        mov word [es:di + 158], 0F80h
        add di, 160
        loop .trow
        mov si, msg1
        call caption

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
        mov si, msg2
        call caption

        ; ---- 3: 640x480, 80 bytes a line, all planes written at once
        mov ax, 0012h
        int 10h
        xor di, di
        mov cx, 480
.prow:  mov byte [es:di], 0AAh
        mov byte [es:di + 79], 55h
        add di, 80
        loop .prow
        mov si, msg3
        call caption

        mov ax, 0003h
        int 10h
        mov si, msg4
        call caption
.stop:  hlt
        jmp .stop

; one 16-line character pattern at DS:BP for character DL
font:   mov ax, 1100h
        mov bx, 1000h
        mov cx, 1
        int 10h
        ret

; the text at DS:SI (ends with 0) in the middle of the screen, in white, then wait for a key
caption:
        mov ah, 2
        xor bh, bh
        mov dx, 0C04h
        int 10h
.c:     lodsb
        or al, al
        jz .k
        mov ah, 0Eh
        mov bx, 000Fh
        int 10h
        jmp .c
.k:     xor ah, ah
        int 16h
        ret

glyph_l: times 16 db 0AAh
glyph_r: times 16 db 055h
msg1:   db '1/3 text: 4 thin lines each side?', 0
msg2:   db '2/3 320x200: 4 lines each side?', 0
msg3:   db '3/3 640x480: 4 thin lines each side?', 0
msg4:   db 'Done. Eject the floppy image, reset.', 0

        times 510 - ($ - $$) db 0
        dw 0AA55h
